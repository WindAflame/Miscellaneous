#!/usr/bin/env sh
set -eu

CERT_SRC="${1:-/tmp/company-ca.crt}"
SCRIPTS_DIR="$(cd "$(dirname "$0")" && pwd)"

# Permanent path used by tool-specific scripts (pip, poetry, …)
CERT_PERMANENT="/usr/local/share/ca-certificates/company-ca.crt"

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

mkdir -p "$(dirname "$CERT_PERMANENT")"
[ "$CERT_SRC" != "$CERT_PERMANENT" ] && cp "$CERT_SRC" "$CERT_PERMANENT"

if command -v python3 > /dev/null 2>&1 || command -v python > /dev/null 2>&1; then
    sh "${SCRIPTS_DIR}/python-tools.sh" "$CERT_PERMANENT"
fi
