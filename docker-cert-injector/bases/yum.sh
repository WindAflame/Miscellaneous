#!/usr/bin/env sh
set -eu

CERT_SRC="${1}"

mkdir -p /etc/pki/ca-trust/source/anchors
cp "$CERT_SRC" /etc/pki/ca-trust/source/anchors/company-ca.crt

if command -v update-ca-trust > /dev/null 2>&1; then
    update-ca-trust extract
else
    mkdir -p /etc/pki/tls/certs
    cat "$CERT_SRC" >> /etc/pki/tls/certs/ca-bundle.crt
fi
