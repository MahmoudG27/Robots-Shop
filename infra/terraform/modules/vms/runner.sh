#!/bin/bash
# ------------------------------------------------------------------------------
# Runner VM bootstrap script for Ubuntu 26.04 LTS (resolute)
# Runs as root via cloud-init custom_data - fully non-interactive.
# Installs pinned versions of: Azure CLI, kubectl, Docker, Helm, GitHub Actions runner
# Log: /var/log/runner-setup.log
# ------------------------------------------------------------------------------
set -euo pipefail

exec > >(tee -a /var/log/runner-setup.log) 2>&1

# ============================ Pinned versions =================================
# Versions below are verified to exist for Ubuntu 26.04 (resolute).
AZ_CLI_VERSION="2.93.0"        # Azure CLI
KUBECTL_VERSION="1.36.5"       # kubectl - keep within +/-1 minor of the AKS version
DOCKER_VERSION="29.10.1"       # Docker CE
HELM_VERSION="3.22.1"          # Helm 3.x (Helm 4 has breaking changes)
GH_RUNNER_VERSION="2.338.2"    # GitHub Actions runner (actions/runner releases)
GH_RUNNER_SHA256_X64="baebf204307bac6193480852732f0aba2ae97b6c5597c244f4d5558390147c40"
GH_RUNNER_SHA256_ARM64="670adb2f268fe21dcbb58b3db0e0aa9d5b3bddfe2c651481336e561ff86de945"
EXPECTED_CODENAME="resolute"   # Ubuntu 26.04 LTS
# ==============================================================================

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a      # stop needrestart from prompting
APT_OPTS=(-y -q -o DPkg::Lock::Timeout=600 -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold)

log() { echo "[$(date '+%F %T')] $*"; }

ARCH="$(dpkg --print-architecture)"   # amd64 / arm64
. /etc/os-release
DIST="${VERSION_CODENAME}"

if [[ "${DIST}" != "${EXPECTED_CODENAME}" ]]; then
    log "WARNING: this script targets Ubuntu 26.04 (${EXPECTED_CODENAME}) but found '${DIST}'. Pinned versions may not exist."
fi

# Admin user created by Azure (first regular user, UID 1000)
ADMIN_USER="$(getent passwd 1000 | cut -d: -f1 || true)"

apt_update() { apt-get update -q -o DPkg::Lock::Timeout=600; }

# Resolve the full apt version string for a package that starts with a given version
# usage: resolve_apt_version <package> <version-prefix>
resolve_apt_version() {
    local pkg="$1" prefix="$2" ver
    ver="$(apt-cache madison "$pkg" | awk -F'|' -v p="$prefix" '{gsub(/ /,"",$2); if (index($2, p) == 1) print $2}' | head -n1 || true)"
    if [[ -z "$ver" ]]; then
        log "ERROR: version '${prefix}' of '${pkg}' not found in apt repos. Available:"
        apt-cache madison "$pkg" | head -n 10 >&2 || true
        exit 1
    fi
    echo "$ver"
}

# ------------------------------------------------------------------------------
log "Installing base packages"
apt_update
apt-get install "${APT_OPTS[@]}" ca-certificates curl tar
install -m 0755 -d /etc/apt/keyrings

######################################################################################################################################################################

# Install Azure CLI (pinned) - deb822 source format (default on Ubuntu 24.04+)
log "Installing Azure CLI ${AZ_CLI_VERSION}"
curl -fsSL https://packages.microsoft.com/keys/microsoft.asc -o /etc/apt/keyrings/microsoft.asc
chmod a+r /etc/apt/keyrings/microsoft.asc
cat > /etc/apt/sources.list.d/azure-cli.sources <<EOF
Types: deb
URIs: https://packages.microsoft.com/repos/azure-cli/
Suites: ${DIST}
Components: main
Architectures: ${ARCH}
Signed-By: /etc/apt/keyrings/microsoft.asc
EOF
apt_update
AZ_PKG_VERSION="$(resolve_apt_version azure-cli "${AZ_CLI_VERSION}-")"
apt-get install "${APT_OPTS[@]}" --allow-downgrades "azure-cli=${AZ_PKG_VERSION}"
apt-mark hold azure-cli

######################################################################################################################################################################

# Install kubectl (pinned binary + checksum verification)
log "Installing kubectl v${KUBECTL_VERSION}"
TMP_DIR="$(mktemp -d)"
curl -fsSLo "${TMP_DIR}/kubectl"        "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl"
curl -fsSLo "${TMP_DIR}/kubectl.sha256" "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/${ARCH}/kubectl.sha256"
echo "$(cat "${TMP_DIR}/kubectl.sha256")  ${TMP_DIR}/kubectl" | sha256sum --check
install -o root -g root -m 0755 "${TMP_DIR}/kubectl" /usr/local/bin/kubectl
rm -rf "${TMP_DIR}"

# Enable bash completion + alias for kubectl (for the admin user and root)
for RC in /root/.bashrc ${ADMIN_USER:+/home/${ADMIN_USER}/.bashrc}; do
    if [[ -f "$RC" ]] && ! grep -q "kubectl completion bash" "$RC"; then
        cat <<'EOF' >> "$RC"

# kubectl completion & alias
source <(kubectl completion bash)
alias k=kubectl
complete -o default -F __start_kubectl k
EOF
    fi
done

##########################################################################################################################################################################

# Install Docker CE (pinned, from the official Docker repo)
log "Installing Docker ${DOCKER_VERSION}"

# Remove conflicting distro packages - only the ones that are actually installed
CONFLICTING_PKGS=(docker.io docker-doc docker-compose docker-compose-v2 podman-docker containerd runc)
INSTALLED_CONFLICTS=()
for p in "${CONFLICTING_PKGS[@]}"; do
    if dpkg-query -W -f='${Status}' "$p" 2>/dev/null | grep -q "install ok installed"; then
        INSTALLED_CONFLICTS+=("$p")
    fi
done
if (( ${#INSTALLED_CONFLICTS[@]} > 0 )); then
    apt-get remove "${APT_OPTS[@]}" "${INSTALLED_CONFLICTS[@]}"
fi

curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
cat > /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/ubuntu
Suites: ${DIST}
Components: stable
Architectures: ${ARCH}
Signed-By: /etc/apt/keyrings/docker.asc
EOF
apt_update
DOCKER_PKG_VERSION="$(resolve_apt_version docker-ce "5:${DOCKER_VERSION}-")"
apt-get install "${APT_OPTS[@]}" --allow-downgrades \
    "docker-ce=${DOCKER_PKG_VERSION}" \
    "docker-ce-cli=${DOCKER_PKG_VERSION}" \
    containerd.io docker-buildx-plugin docker-compose-plugin
apt-mark hold docker-ce docker-ce-cli
systemctl enable --now docker

if [[ -n "${ADMIN_USER}" ]]; then
    usermod -aG docker "${ADMIN_USER}"
fi

##########################################################################################################################################################################

# Install Helm (pinned binary + checksum verification)
log "Installing Helm v${HELM_VERSION}"
TMP_DIR="$(mktemp -d)"
HELM_TAR="helm-v${HELM_VERSION}-linux-${ARCH}.tar.gz"
curl -fsSLo "${TMP_DIR}/${HELM_TAR}"        "https://get.helm.sh/${HELM_TAR}"
curl -fsSLo "${TMP_DIR}/${HELM_TAR}.sha256" "https://get.helm.sh/${HELM_TAR}.sha256sum"
(cd "${TMP_DIR}" && sha256sum --check "${HELM_TAR}.sha256")
tar -xzf "${TMP_DIR}/${HELM_TAR}" -C "${TMP_DIR}"
install -o root -g root -m 0755 "${TMP_DIR}/linux-${ARCH}/helm" /usr/local/bin/helm
rm -rf "${TMP_DIR}"

##########################################################################################################################################################################

# Install the GitHub Actions runner (pinned + checksum). Registration needs a
# short-lived token, so it is a manual one-time step after the VM boots:
#   GitHub repo -> Settings -> Actions -> Runners -> New self-hosted runner -> copy the token
#   sudo -u <admin> bash -c 'cd /opt/actions-runner && ./config.sh --url https://github.com/<owner>/<repo> --token <TOKEN> --labels aks-private --unattended'
#   cd /opt/actions-runner && sudo ./svc.sh install <admin> && sudo ./svc.sh start
log "Installing GitHub Actions runner v${GH_RUNNER_VERSION}"
case "${ARCH}" in
    amd64) GH_ARCH="x64";   GH_SHA="${GH_RUNNER_SHA256_X64}" ;;
    arm64) GH_ARCH="arm64"; GH_SHA="${GH_RUNNER_SHA256_ARM64}" ;;
    *) log "ERROR: unsupported architecture ${ARCH}"; exit 1 ;;
esac
GH_TAR="actions-runner-linux-${GH_ARCH}-${GH_RUNNER_VERSION}.tar.gz"
RUNNER_DIR="/opt/actions-runner"
TMP_DIR="$(mktemp -d)"
curl -fsSLo "${TMP_DIR}/${GH_TAR}" "https://github.com/actions/runner/releases/download/v${GH_RUNNER_VERSION}/${GH_TAR}"
echo "${GH_SHA}  ${TMP_DIR}/${GH_TAR}" | sha256sum --check
mkdir -p "${RUNNER_DIR}"
tar -xzf "${TMP_DIR}/${GH_TAR}" -C "${RUNNER_DIR}"
"${RUNNER_DIR}/bin/installdependencies.sh"
if [[ -n "${ADMIN_USER}" ]]; then
    chown -R "${ADMIN_USER}:${ADMIN_USER}" "${RUNNER_DIR}"
fi
rm -rf "${TMP_DIR}"

##########################################################################################################################################################################

log "Installed versions:"
az version --output table || true
kubectl version --client
docker --version
helm version --short
log "Runner setup completed successfully"
