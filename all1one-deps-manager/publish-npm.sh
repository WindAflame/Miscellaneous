#!/bin/bash
set -uo pipefail

PACKAGE_LOCATION=${1:-tarballs}
REGISTRY=${2:-https://registry.npmjs.org}
LOG_FILE=${LOG_FILE:-publish.log}
PACKAGES_FILE="packages_published.txt"

# Counters
PUBLISHED_COUNT=0
SKIPPED_COUNT=0
EXISTS_COUNT=0
ERROR_COUNT=0

usage() {
    echo "Usage: $(basename "$0") [PACKAGE_LOCATION] [REGISTRY]"
    echo ""
    echo "Arguments:"
    echo "  PACKAGE_LOCATION  Directory containing .tgz packages (default: tarballs)"
    echo "  REGISTRY          npm registry URL (default: https://registry.npmjs.org)"
    echo ""
    echo "Environment:"
    echo "  LOG_FILE  Log file path (default: publish.log)"
    exit 0
}

check_requirements() {
    check_commands
    check_package_location
    check_registry_access   
    check_npm_credentials
    echo "All requirements met."
    echo "Package location: $PACKAGE_LOCATION"
    echo "Registry: $REGISTRY"
    echo ""
}

check_commands() {
    for cmd in npm curl; do
        if ! command -v "$cmd" &> /dev/null; then
            echo "Error: $cmd is not installed" >&2
            echo "Please install $cmd and try again" >&2
            exit 1
        fi
    done
}

check_package_location() {
    PACKAGE_LOCATION=$(normalize_path "$PACKAGE_LOCATION")

    if [ ! -d "$PACKAGE_LOCATION" ]; then
        echo "Error: Package location $PACKAGE_LOCATION not found"
        exit 1
    fi
    if [ ! -r "$PACKAGE_LOCATION" ]; then
        echo "Error: Cannot read package location $PACKAGE_LOCATION"
        echo "Please check your permissions"
        exit 1
    fi
}

check_registry_access() {
    if ! npm ping --registry="$REGISTRY" &> /dev/null; then
        echo "Error: Cannot access npm registry at $REGISTRY"
        echo "Please check your network connection and registry URL"
        exit 1
    fi
    if ! npm whoami --registry="$REGISTRY" &> /dev/null; then
        echo "Error: Not logged in to registry $REGISTRY"
        echo "Please login using: npm login --registry=$REGISTRY"
        exit 1
    fi
}

check_npm_credentials() {
    local current_registry
    current_registry=$(npm config get registry)
    if [[ "$current_registry" != "$REGISTRY" ]]; then
        echo "[FAIL] npm registry is $current_registry, expected $REGISTRY" >&2
        echo "Run: npm config set registry $REGISTRY && npm login --registry=$REGISTRY"
        return 1
    fi

    local auth_header
    auth_header=$(get_npm_auth_header)
    if [[ -z "$auth_header" ]]; then
        echo "[FAIL] No auth token found for $REGISTRY" >&2
        echo "Run: npm login --registry=$REGISTRY"
        return 1
    fi

    echo "[OK] npm configured for $REGISTRY"
}

get_npm_auth_header() {
    local host_path token
    host_path=$(echo "$REGISTRY" | sed -E 's#^https?://##')
    token=$(npm config get "//${host_path}:_authToken" 2>/dev/null)
    [[ -n "$token" && "$token" != "undefined" ]] && echo "$token"
}

is_windows_path() {
    [[ "$1" =~ ^[a-zA-Z]:[/\\] ]]
}

normalize_path() {
    local path="$1"
    if ! is_windows_path "$path"; then
        echo "$path"
        return
    fi
    if grep -qEi "(Microsoft|WSL)" /proc/version 2>/dev/null; then
        wslpath -u "$path"
    else
        # Git Bash / Cygwin : C:\foo\bar → /c/foo/bar
        echo "$path" | tr '\\' '/' | sed -E 's|^([a-zA-Z]):/|/\L\1/|'
    fi
}

publish_packages() {
    : > "$LOG_FILE"
    
    echo "Starting package publication..."
    echo "======================================"

    local package_count=$(find "$PACKAGE_LOCATION" -regex ".*\.tgz" | wc -l)
    echo "Found $package_count package(s) to process"
    echo ""

    for file in $(find "$PACKAGE_LOCATION" -regex ".*\.tgz"); do
        [[ -f "$file" ]] || continue
        local name output
        name=$(basename "$file")

        echo "[PUBLISH] $name" | tee -a "$LOG_FILE"
        # --provenance=false: some packages ship "publishConfig.provenance":
        # true for their real GitHub Actions release; that needs an OIDC
        # token from a supported CI provider that a private/internal
        # registry mirror never has, so force it off (the CLI flag beats
        # publishConfig; a plain npm_config_provenance env var does not).
        if output=$(npm publish "$file" --registry="$REGISTRY" --provenance=false 2>&1); then
            echo "[OK] $name" | tee -a "$LOG_FILE"
            echo "$name" >> "$PACKAGES_FILE"
            (( PUBLISHED_COUNT++ )) || true
        else
            if echo "$output" | grep -qiE "EPUBLISHCONFLICT|already been published|cannot publish over|E409|E400"; then
                echo "[FAIL_EXISTS] $name" | tee -a "$LOG_FILE"
                (( EXISTS_COUNT++ )) || true
            else
                echo "[FAIL] $name" | tee -a "$LOG_FILE" >&2
                (( ERROR_COUNT++ )) || true
            fi
        fi
    done

    echo "Publication process completed"
}

generate_summary() {
    echo ""
    echo "======================================"
    echo "Summary:"
    echo "  - Published: $PUBLISHED_COUNT"
    echo "  - Skipped: $SKIPPED_COUNT"
    if [ $ERROR_COUNT -gt 0 ]; then
        echo "  - Errors: $ERROR_COUNT"
    fi
    echo "  - Detailed logs: $LOG_FILE"
    echo "  - Published packages list: $PACKAGES_FILE"
    echo "======================================"
}

# Main
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && usage
check_requirements
publish_packages
generate_summary