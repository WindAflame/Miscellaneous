#!/usr/bin/env sh
set -eu

CERT_SRC="${1}"

PYTHON_BIN=""
command -v python3 > /dev/null 2>&1 && PYTHON_BIN="python3"
command -v python  > /dev/null 2>&1 && [ -z "$PYTHON_BIN" ] && PYTHON_BIN="python"

# Append to certifi bundle (covers twine, poetry, any requests-based tool)
if [ -n "$PYTHON_BIN" ]; then
    "$PYTHON_BIN" -c "
import sys
try:
    import certifi
    with open(certifi.where(), 'ab') as bundle, open(sys.argv[1], 'rb') as cert:
        bundle.write(cert.read())
    print('cert appended to certifi: ' + certifi.where())
except ImportError:
    pass
" "$CERT_SRC"
fi

# pip global cert config
if command -v pip3 > /dev/null 2>&1; then
    pip3 config set global.cert "$CERT_SRC" --quiet
elif command -v pip > /dev/null 2>&1; then
    pip config set global.cert "$CERT_SRC" --quiet
fi

# poetry
if command -v poetry > /dev/null 2>&1; then
    poetry config certificates.ca-bundle "$CERT_SRC"
fi
