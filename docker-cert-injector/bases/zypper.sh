#!/usr/bin/env sh
set -eu

CERT_SRC="${1}"

cp "$CERT_SRC" /etc/pki/trust/anchors/company-ca.crt
update-ca-certificates
