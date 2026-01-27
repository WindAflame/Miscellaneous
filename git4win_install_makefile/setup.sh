#!/bin/bash
# Script to install 'make' on Git Bash for Windows
# Based on: https://gist.github.com/evanwill/0207876c3243bbb6863e65ec5dc3f058

set -e

MAKE_ZIP="make-4.4.1-without-guile-w32-bin.zip"
DOWNLOAD_URL="https://sourceforge.net/projects/ezwinports/files/${MAKE_ZIP}/download"
GIT_MINGW64="/mingw64"
VERBOSE=false
UNINSTALL=false

# Parse options
while getopts "vu" opt; do
    case $opt in
        v) VERBOSE=true ;;
        u) UNINSTALL=true ;;
        *) ;;
    esac
done

# Check if all requirements are met
check_requirements() {
    local errors=0

    echo "Checking requirements..."

    # Check if running in Git Bash
    if [[ ! -d "$GIT_MINGW64" ]]; then
        echo "  [FAIL] Not running in Git Bash (missing $GIT_MINGW64)"
        ((errors++))
    else
        echo "  [OK] Git Bash environment detected"
    fi

    # Check for wget
    if ! command -v wget &> /dev/null; then
        echo "  [FAIL] wget is not installed"
        ((errors++))
    else
        echo "  [OK] wget is available"
    fi

    # Check for unzip
    if ! command -v unzip &> /dev/null; then
        echo "  [FAIL] unzip is not installed"
        ((errors++))
    else
        echo "  [OK] unzip is available"
    fi

    if [[ $errors -gt 0 ]]; then
        echo "Requirements check failed with $errors error(s)"
        return 1
    fi

    echo "All requirements met!"
}

# Install make
setup() {
    # Check if already installed
    if command -v make &> /dev/null; then
        echo ""
        echo "make is already installed: $(make --version | head -n1)"
        read -p "Do you want to reinstall? (y/N) " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            return 0
        fi
    fi

    # Create temp directory
    local temp_dir
    temp_dir=$(mktemp -d)

    # Download make
    echo ""
    echo "Downloading ${MAKE_ZIP}..."
    if $VERBOSE; then
        wget -O "${temp_dir}/${MAKE_ZIP}" "$DOWNLOAD_URL"
    else
        wget -q -O "${temp_dir}/${MAKE_ZIP}" "$DOWNLOAD_URL"
    fi

    # Extract
    echo "Extracting..."
    if $VERBOSE; then
        unzip -o "${temp_dir}/${MAKE_ZIP}" -d "${temp_dir}/make"
    else
        unzip -q -o "${temp_dir}/${MAKE_ZIP}" -d "${temp_dir}/make"
    fi

    # Copy files to mingw64 (without overwriting existing files)
    echo "Installing to ${GIT_MINGW64}..."
    cp -rn "${temp_dir}/make/"* "$GIT_MINGW64/"

    # Cleanup
    echo "Cleaning up..."
    rm -rf "$temp_dir"
}

# Uninstall make
uninstall() {
    if ! command -v make &> /dev/null; then
        echo "make is not installed"
        return 0
    fi

    echo "Uninstalling make..."

    local make_path
    make_path=$(which make)

    if [[ "$make_path" == "/mingw64/bin/make" ]]; then
        rm -f "$make_path"
        echo "Removed $make_path"
    else
        echo "make is not installed in mingw64, skipping: $make_path"
        return 1
    fi
}

# Show installation status
status() {
    echo ""
    echo "Installation status:"

    if command -v make &> /dev/null; then
        echo "  [INSTALLED] make is available"
        echo "  Version: $(make --version | head -n1)"
        echo "  Path: $(which make)"
    else
        echo "  [NOT INSTALLED] make is not available"
    fi
}

# Main
echo "=== Make installer for Git Bash ==="
echo ""

if $UNINSTALL; then
    uninstall
    status
else
    check_requirements
    setup
    status
fi
