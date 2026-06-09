#!/usr/bin/env sh
set -eu

CERT_SRC="${1:-/tmp/company-ca.crt}"
SCRIPTS_DIR="$(cd "$(dirname "$0")" && pwd)"

if command -v apk > /dev/null 2>&1; then
    sh "${SCRIPTS_DIR}/apk.sh" "$CERT_SRC"
elif command -v apt-get > /dev/null 2>&1; then
    sh "${SCRIPTS_DIR}/apt.sh" "$CERT_SRC"
elif command -v dnf > /dev/null 2>&1; then
    sh "${SCRIPTS_DIR}/dnf.sh" "$CERT_SRC"
elif command -v yum > /dev/null 2>&1; then
    sh "${SCRIPTS_DIR}/yum.sh" "$CERT_SRC"
elif command -v zypper > /dev/null 2>&1; then
    sh "${SCRIPTS_DIR}/zypper.sh" "$CERT_SRC"
else
    echo "ERROR: Unsupported OS — no known package manager found" >&2
    exit 1
fi
