#!/bin/bash
# Script to install 'wget' on Git Bash for Windows
# Based on: https://gist.github.com/evanwill/0207876c3243bbb6863e65ec5dc3f058

set -e

WGET_URL="https://eternallybored.org/misc/wget/1.21.4/64/wget.exe"
GIT_MINGW64_BIN="/mingw64/bin"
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
    if [[ ! -d "$GIT_MINGW64_BIN" ]]; then
        echo "  [FAIL] Not running in Git Bash (missing $GIT_MINGW64_BIN)"
        ((errors++))
    else
        echo "  [OK] Git Bash environment detected"
    fi

    # Check for curl
    if ! command -v curl &> /dev/null; then
        echo "  [FAIL] curl is not installed"
        ((errors++))
    else
        echo "  [OK] curl is available"
    fi

    if [[ $errors -gt 0 ]]; then
        echo "Requirements check failed with $errors error(s)"
        return 1
    fi

    echo "All requirements met!"
}

# Install wget
setup() {
    # Check if already installed
    if command -v wget &> /dev/null; then
        echo ""
        echo "wget is already installed: $(wget --version | head -n1)"
        read -p "Do you want to reinstall? (y/N) " -n 1 -r
        echo
        if [[ ! $REPLY =~ ^[Yy]$ ]]; then
            return 0
        fi
    fi

    # Download wget
    echo ""
    echo "Downloading wget.exe..."
    if $VERBOSE; then
        curl -L -o "${GIT_MINGW64_BIN}/wget.exe" "$WGET_URL"
    else
        curl -sL -o "${GIT_MINGW64_BIN}/wget.exe" "$WGET_URL"
    fi
}

# Uninstall wget
uninstall() {
    if ! command -v wget &> /dev/null; then
        echo "wget is not installed"
        return 0
    fi

    echo "Uninstalling wget..."

    local wget_path
    wget_path=$(which wget)

    if [[ "$wget_path" == "/mingw64/bin/wget" ]]; then
        rm -f "$wget_path"
        echo "Removed $wget_path"
    else
        echo "wget is not installed in mingw64, skipping: $wget_path"
        return 1
    fi
}

# Show installation status
status() {
    echo ""
    echo "Installation status:"

    if command -v wget &> /dev/null; then
        echo "  [INSTALLED] wget is available"
        echo "  Version: $(wget --version | head -n1)"
        echo "  Path: $(which wget)"
    else
        echo "  [NOT INSTALLED] wget is not available"
    fi
}

# Main
echo "=== Wget installer for Git Bash ==="
echo ""

if $UNINSTALL; then
    uninstall
    status
else
    check_requirements
    setup
    status
fi
