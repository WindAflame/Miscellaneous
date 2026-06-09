#!/usr/bin/env sh
set -eu

CERT_SRC="${1}"

apk add --no-cache ca-certificates
cp "$CERT_SRC" /usr/local/share/ca-certificates/company-ca.crt
update-ca-certificates
