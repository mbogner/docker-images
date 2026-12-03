#!/usr/bin/env bash
set -e
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" >/dev/null 2>&1 && pwd )"
cd "${DIR}"
source ../../_shared.sh

docker build -t "mbopm/sftp:test" .
docker run -ti --rm \
  -p "127.0.0.1:2222:22" \
  -e "USER_test1=test1" \
  mbopm/sftp:test