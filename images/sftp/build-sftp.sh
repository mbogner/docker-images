#!/usr/bin/env bash
set -e
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
cd "${DIR}"
source ../../_shared.sh

# see Dockerfile for version
docker pull alpine:3
build "sftp" "$PWD" "mbopm/sftp" "1.0.0" "latest"
