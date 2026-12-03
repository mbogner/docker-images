#!/bin/sh
set -eu

: "${SU_PASSWORD:?SU_PASSWORD must be set}"

RBAC_DIR="/home/application/hivemq/extensions/hivemq-file-rbac-extension"

OUTPUT=$(java -jar \
    "$RBAC_DIR/hivemq-file-rbac-extension-$RBAC_VERSION.jar" \
    -p "$SU_PASSWORD")

SU_PASSWORD_HASH=$(printf '%s\n' "$OUTPUT" | tail -n 1)

[ -n "$SU_PASSWORD_HASH" ] || exit 1

sed "s|%%%SU_PASSWORD%%%|$SU_PASSWORD_HASH|g" \
    "$RBAC_DIR/conf/credentials.xml.template" \
    > "$RBAC_DIR/conf/credentials.xml"

unset SU_PASSWORD SU_PASSWORD_HASH OUTPUT

exec "$@"