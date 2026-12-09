
# ============================================================
# Point-to-Site VPN Certificate Generator
# Modern PowerShell 5.1 / PowerShell 7
# ============================================================

$ErrorActionPreference = 'Stop'

# Output directory
$OutputPath = Join-Path $PWD 'P2SCertificates'

New-Item -ItemType Directory -Path $OutputPath -Force | Out-Null

# Certificate settings
$RootCertName = 'CN=P2SRootCert'
$ClientCertName = 'CN=P2SClientCert'

$RootCertPath = Join-Path $OutputPath 'P2SRootCert.cer'
$ClientCertPath = Join-Path $OutputPath 'P2SClientCert.pfx'

try {

    # --------------------------------------------------------
    # 1. Create Root Certificate
    # --------------------------------------------------------

    Write-Host 'Creating Root Certificate...' -ForegroundColor Cyan

    $RootParams = @{
        Type              = 'Custom'
        Subject           = $RootCertName
        KeyAlgorithm      = 'RSA'
        KeyLength         = 2048
        KeySpec           = 'Signature'
        KeyExportPolicy   = 'Exportable'
        KeyUsage          = 'CertSign', 'CRLSign', 'DigitalSignature'
        KeyUsageProperty  = 'Sign'
        HashAlgorithm     = 'SHA256'
        NotAfter          = (Get-Date).AddYears(2)
        CertStoreLocation = 'Cert:\CurrentUser\My'
        TextExtension     = @(
            '2.5.29.19={critical}{text}ca=true&pathlength=0'
        )
    }

    $RootCert = New-SelfSignedCertificate @RootParams

    # Export Root public certificate
    Export-Certificate `
        -Cert $RootCert `
        -FilePath $RootCertPath `
        -Type CERT | Out-Null

    Write-Host 'Root certificate exported successfully.' -ForegroundColor Green

    # --------------------------------------------------------
    # 2. Create Client Certificate
    # --------------------------------------------------------

    Write-Host 'Creating Client Certificate...' -ForegroundColor Cyan

    $ClientParams = @{
        Type              = 'Custom'
        Subject           = $ClientCertName
        DnsName           = 'P2SClientCert'
        KeyAlgorithm      = 'RSA'
        KeyLength         = 2048
        KeySpec           = 'Signature'
        KeyExportPolicy   = 'Exportable'
        KeyUsage          = 'DigitalSignature'
        HashAlgorithm     = 'SHA256'
        NotAfter          = (Get-Date).AddMonths(18)
        CertStoreLocation = 'Cert:\CurrentUser\My'
        Signer            = $RootCert
        TextExtension     = @(
            '2.5.29.37={text}1.3.6.1.5.5.7.3.2'
        )
    }

    $ClientCert = New-SelfSignedCertificate @ClientParams

    # --------------------------------------------------------
    # 3. Export Client Certificate as PFX
    # --------------------------------------------------------

    Write-Host 'Exporting Client Certificate...' -ForegroundColor Cyan

    $CertPwd = Read-Host 'Enter a password for the PFX file' -AsSecureString

    Export-PfxCertificate `
        -Cert $ClientCert `
        -FilePath $ClientCertPath `
        -Password $CertPwd `
        -ChainOption BuildChain | Out-Null

    # --------------------------------------------------------
    # 4. Summary
    # --------------------------------------------------------

    Write-Host ''
    Write-Host 'Certificate generation completed!' -ForegroundColor Green

    Write-Host "Root Certificate : $RootCertPath"
    Write-Host "Client Certificate: $ClientCertPath"

    Write-Host "Root Thumbprint  : $($RootCert.Thumbprint)"
    Write-Host "Client Thumbprint: $($ClientCert.Thumbprint)"

}
catch {
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
    throw
}
