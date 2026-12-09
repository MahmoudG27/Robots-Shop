#!/bin/sh
#
# Build (and optionally push) the load-gen image.
#   REPO=<registry> TAG=<tag> ./build.sh [push]
# REPO/TAG can also come from ../.env if it exists.

[ -f ../.env ] && eval "$(grep -E '^[A-Z_]+=' ../.env)"

: "${REPO:?set REPO (e.g. acrrobotshopdeveastus01.azurecr.io)}"
TAG=${TAG:-latest}

echo "Repo $REPO"
echo "Tag $TAG"

docker build -t "${REPO}/load-gen:${TAG}" . && docker tag "${REPO}/load-gen:${TAG}" "${REPO}/load-gen:latest" || exit 1

if [ "$1" = "push" ]
then
    echo "pushing..."
    docker push "${REPO}/load-gen:${TAG}"
    docker push "${REPO}/load-gen:latest"
fi
