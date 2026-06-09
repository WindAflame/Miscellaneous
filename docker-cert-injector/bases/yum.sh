#!/usr/bin/env sh
set -eu

CERT_SRC="${1}"

yum install -y ca-certificates
cp "$CERT_SRC" /etc/pki/ca-trust/source/anchors/company-ca.crt
update-ca-trust extract
yum clean all
