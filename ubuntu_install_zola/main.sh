#!/usr/bin/env bash
set -uo pipefail

# main.sh — Installs or updates the Zola static site generator from the
# official GitHub release tarball.
#
# Usage: ./main.sh [-v|--version <version>]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DEFAULT_ZOLA_VERSION="0.22.1"

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") [-v|--version <version>]

Installs or updates Zola from the official GitHub release tarball
(default version: ${DEFAULT_ZOLA_VERSION}). Does nothing if the requested
version is already installed.

Options:
  -v, --version <version>  Zola version to install, e.g. 0.23.6 or v0.23.6
                           (overrides ZOLA_VERSION)
  -h, --help               Show this help

Environment (.env or exported):
  ZOLA_VERSION  Zola version to install       (default: ${DEFAULT_ZOLA_VERSION})
  ARCH          CPU arch: x86_64 or aarch64   (default: uname -m)
  INSTALL_DIR   Installation directory        (default: /usr/local/bin)
EOF
}

check_args() {
    local cli_version=""
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help) usage; exit 0 ;;
            -v|--version)
                [[ -z "${2:-}" ]] && { echo "Error: $1 requires a value" >&2; exit 1; }
                cli_version="$2"; shift 2 ;;
            --version=*) cli_version="${1#*=}"; shift ;;
            *) echo "Error: unknown argument: $1" >&2; usage >&2; exit 1 ;;
        esac
    done
    ZOLA_VERSION="${cli_version:-${ZOLA_VERSION:-$DEFAULT_ZOLA_VERSION}}"
    ZOLA_VERSION="${ZOLA_VERSION#v}"
    if [[ ! "$ZOLA_VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "Error: invalid version: $ZOLA_VERSION (expected X.Y.Z)" >&2
        exit 1
    fi
    ARCH="${ARCH:-$(uname -m)}"
    INSTALL_DIR="${INSTALL_DIR:-/usr/local/bin}"
}

check_requirements() {
    local cmd
    for cmd in wget tar sudo; do
        command -v "$cmd" &>/dev/null || { echo "Error: $cmd is not installed" >&2; exit 1; }
    done
    case "$ARCH" in
        x86_64|aarch64) ;;
        *) echo "Error: unsupported arch: $ARCH (expected x86_64 or aarch64)" >&2; exit 1 ;;
    esac
}

setup() {
    PLATFORM="${ARCH}-unknown-linux-gnu"
    ZOLA_TARBALL="zola-v${ZOLA_VERSION}-${PLATFORM}.tar.gz"
    ZOLA_URL="https://github.com/getzola/zola/releases/download/v${ZOLA_VERSION}/${ZOLA_TARBALL}"
    WORK_DIR="$(mktemp -d)"
    trap 'rm -rf "$WORK_DIR"' EXIT
}

check_current_version() {
    command -v zola &>/dev/null || return 0

    local installed
    installed="$(zola --version | awk '{print $2}')"
    if [[ "$installed" == "$ZOLA_VERSION" ]]; then
        echo "Zola v${ZOLA_VERSION} is already installed."
        exit 0
    fi
    echo "Zola v${installed} is installed. Switching to v${ZOLA_VERSION}..."
}

download_tarball() {
    echo "Downloading ${ZOLA_URL}"
    if ! wget -q -O "${WORK_DIR}/${ZOLA_TARBALL}" "$ZOLA_URL"; then
        echo "Error: download failed (does v${ZOLA_VERSION} exist for ${PLATFORM}?)" >&2
        exit 1
    fi
    tar xzf "${WORK_DIR}/${ZOLA_TARBALL}" -C "$WORK_DIR" zola || {
        echo "Error: failed to extract ${ZOLA_TARBALL}" >&2
        exit 1
    }
}

remove_existing() {
    local current
    current="$(command -v zola 2>/dev/null)" || return 0
    [[ "$current" == "${INSTALL_DIR}/zola" ]] && return 0
    echo "Removing existing Zola at ${current}..."
    sudo rm -f "$current"
}

install_zola() {
    echo "Installing Zola to ${INSTALL_DIR}..."
    sudo install -m 755 "${WORK_DIR}/zola" "${INSTALL_DIR}/zola"
    hash -r
    zola --version
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Installing Zola v${ZOLA_VERSION} for ${PLATFORM}"
    check_current_version
    download_tarball
    remove_existing
    install_zola
    echo "Done. Run 'zola' to get started."
}

main "$@"
