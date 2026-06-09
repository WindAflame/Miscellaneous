#!/usr/bin/env sh
set -eu

CERT_SRC="${1}"

apt-get update -qq
apt-get install -y --no-install-recommends ca-certificates
cp "$CERT_SRC" /usr/local/share/ca-certificates/company-ca.crt
update-ca-certificates
apt-get clean && rm -rf /var/lib/apt/lists/*
