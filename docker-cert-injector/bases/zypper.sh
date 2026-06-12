#!/usr/bin/env sh
set -eu

CERT_SRC="${1}"

mkdir -p /etc/pki/trust/anchors
cp "$CERT_SRC" /etc/pki/trust/anchors/company-ca.crt

if command -v update-ca-certificates > /dev/null 2>&1; then
    update-ca-certificates
else
    mkdir -p /etc/ssl/certs
    cat "$CERT_SRC" >> /etc/ssl/certs/ca-certificates.crt
fi
