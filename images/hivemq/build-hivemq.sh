#!/usr/bin/env bash
set -e
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
cd "${DIR}"
source ../../_shared.sh

# see https://github.com/hivemq/hivemq-community-edition/releases
HIVEMQ_VERSION="2026.5"
$DOWNLOADS_SCRIPT "https://github.com/hivemq/hivemq-community-edition/releases/download/$HIVEMQ_VERSION/hivemq-ce-$HIVEMQ_VERSION.zip" "hivemq-ce-$HIVEMQ_VERSION.zip"
cp "$DOWNLOADS_DIR/hivemq-ce-$HIVEMQ_VERSION.zip" ./hivemq-ce.zip

RBAC_VERSION="4.6.20"
$DOWNLOADS_SCRIPT "https://github.com/hivemq/hivemq-file-rbac-extension/releases/download/$RBAC_VERSION/hivemq-file-rbac-extension-$RBAC_VERSION.zip" "hivemq-file-rbac-extension-$RBAC_VERSION.zip"
cp "$DOWNLOADS_DIR/hivemq-file-rbac-extension-$RBAC_VERSION.zip" ./hivemq-file-rbac-extension.zip

docker pull alpine:3
docker pull mbopm/corretto:jre-lts-alpine

build "docker-hivemq" "$PWD" "mbopm/hivemq" "$HIVEMQ_VERSION" "latest"
rm -f ./*.zip
