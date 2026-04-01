#!/bin/bash
set -uo pipefail

ZOLA_VERSION=0.22.1
PLATFORM=x86_64-unknown-linux
ZOLA_BINARY_TARBALL=zola-v$ZOLA_VERSION-$PLATFORM-gnu.tar.gz

usage() {
    echo "Usage: $(basename "$0")"
    echo ""
    echo "Installs or updates Zola v$ZOLA_VERSION for $PLATFORM."
    exit 0
}

check_current_version() {
    if ! command -v zola &> /dev/null; then
        return 1
    fi

    local installed
    installed=$(zola --version | awk '{print $2}')
    if [ "$installed" == "$ZOLA_VERSION" ]; then
        echo "Zola v$ZOLA_VERSION is already installed."
        exit 0
    fi

    echo "A different version of Zola is installed (v$installed). Updating to v$ZOLA_VERSION..."
}

download_tarball() {
    if [ -f "$ZOLA_BINARY_TARBALL" ]; then
        return 0
    fi

    echo "Downloading Zola binary tarball..."
    wget "https://github.com/getzola/zola/releases/download/v$ZOLA_VERSION/$ZOLA_BINARY_TARBALL"
}

remove_existing() {
    if command -v zola &> /dev/null; then
        echo "Removing existing Zola installation..."
        sudo rm "$(which zola)"
    fi
}

install_zola() {
    echo "Installing Zola..."
    sudo tar xf "$ZOLA_BINARY_TARBALL" -C /usr/local/bin zola
    zola --version
}

cleanup() {
    rm -f "$ZOLA_BINARY_TARBALL"
}

# Main
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && usage

echo "Installing Zola v$ZOLA_VERSION for $PLATFORM"
check_current_version
download_tarball
remove_existing
install_zola
cleanup
echo "Zola v$ZOLA_VERSION installation complete. Run 'zola' to get started."