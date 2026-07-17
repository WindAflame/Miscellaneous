#!/bin/bash
set -uo pipefail

REGISTRY_URL=
PACKAGES_PATH=/mnt/shared/apps/pypi
SCRIPTPATH=$(dirname "$(readlink -f "$0")")
CERT_LOCATION="$SCRIPTPATH/registry.cert"
OUTPUT_FILE="$SCRIPTPATH/pypi_packages_version.txt"

# Checks that the required tools are available and that the mandatory
# parameters (REGISTRY_URL, certificate) are set.
# Exits with code 1 if a condition is not met.
check_requirements() {
    for cmd in curl twine jq; do
        command -v "$cmd" &>/dev/null || { echo "Error: $cmd is not installed" >&2; exit 1; }
    done
    [[ -n "$REGISTRY_URL" ]]    || { echo "Error: REGISTRY_URL is not set. Use -u <url>" >&2; exit 1; }
    [[ -f "$CERT_LOCATION" ]]   || { echo "Error: Certificate not found: $CERT_LOCATION" >&2; exit 1; }
    [[ -d "$PACKAGES_PATH" ]]   || { echo "Error: Packages directory not found: $PACKAGES_PATH" >&2; exit 1; }
}

# Checks registry availability via a HEAD request.
# Returns 1 if the registry is unreachable or returns a server error (5xx).
ping_registry() {
    local http_code exit_code
    http_code=$(curl -o /dev/null --cacert "$CERT_LOCATION" --max-time 5 --silent \
        --write-out "%{http_code}" "$REGISTRY_URL")
    exit_code=$?

    if [[ $exit_code -ne 0 ]]; then
        echo "[FAIL] Cannot reach $REGISTRY_URL (curl exit $exit_code)" >&2
        return 1
    fi
    if [[ "$http_code" =~ ^5 ]]; then
        echo "[FAIL] Registry server error (HTTP $http_code)" >&2
        return 1
    fi
    echo "[OK] Registry is reachable (HTTP $http_code)"
}

# Interactively prompts for Twine credentials if the TWINE_USERNAME /
# TWINE_PASSWORD environment variables are not set.
check_twine_credentials() {
    if [[ -z "${TWINE_USERNAME:-}" ]]; then
        read -rp "Twine username: " TWINE_USERNAME
        export TWINE_USERNAME
    fi
    if [[ -z "${TWINE_PASSWORD:-}" ]]; then
        read -rsp "Twine password: " TWINE_PASSWORD
        echo
        export TWINE_PASSWORD
    fi
}

# Fetches the list of file names already published in the registry
# repository. Handles pagination via continuationToken (50 assets per
# page). Emits one file name per line on stdout.
fetch_registry_assets() {
    local token=""
    while true; do
        local url="$REGISTRY_URL/service/rest/v1/search/assets?repository=pipy${token:+&continuationToken=$token}"
        local response
        response=$(curl --cacert "$CERT_LOCATION" --silent \
            -u "$TWINE_USERNAME:$TWINE_PASSWORD" "$url")

        echo "$response" | jq -r '.items[].path' | sed 's|.*/||'

        token=$(echo "$response" | jq -r '.continuationToken // empty')
        [[ -z "$token" ]] && break
    done
}

# Compares local files with the assets already in the registry, then
# uploads only the missing files in a single twine call.
# Strategy: 1 API request (+ pagination if needed) to list what already
# exists, then 1 single twine call for all the new files.
publish_packages() {
    echo "Fetching existing assets from registry..."
    local existing
    existing=$(fetch_registry_assets)

    local new_files=()
    for file in "$PACKAGES_PATH"/*; do
        [[ -f "$file" ]] || continue
        local name
        name=$(basename "$file")
        if echo "$existing" | grep -qF "$name"; then
            echo "[SKIP] $name"
        else
            new_files+=("$file")
        fi
    done

    if [[ ${#new_files[@]} -eq 0 ]]; then
        echo "[OK] All packages already published, nothing to upload."
        return
    fi

    echo "Uploading ${#new_files[@]} new package(s)..."
    twine upload --cert "$CERT_LOCATION" --non-interactive \
        --repository-url "$REGISTRY_URL/repository/pipy/" "${new_files[@]}"
}

# Generates or updates the release notes file by listing the names and
# versions of the wheels present in PACKAGES_PATH.
release_notes() {
    local temp_file
    temp_file=$(mktemp)

    while IFS= read -r -d '' file; do
        local package name version
        package=$(basename "$file" .whl)
        name=$(cut -d- -f1 <<< "$package")
        version=$(cut -d- -f2 <<< "$package")
        [[ -n "$name" && -n "$version" ]] && echo "$name = $version"
    done < <(find "$PACKAGES_PATH" -name "*.whl" -print0) | sort -u > "$temp_file"

    if [[ -f "$OUTPUT_FILE" ]]; then
        sort -u "$OUTPUT_FILE" "$temp_file" > "$OUTPUT_FILE.tmp"
        mv "$OUTPUT_FILE.tmp" "$OUTPUT_FILE"
        rm -f "$temp_file"
    else
        mv "$temp_file" "$OUTPUT_FILE"
    fi

    echo "Release notes updated: $OUTPUT_FILE"
}

usage() {
    echo "Usage: $0 -u <REGISTRY_URL> [-p <PACKAGES_PATH>] [-c <CERT>]"
    exit 1
}

while getopts ":u:p:c:" opt; do
    case ${opt} in
        u) REGISTRY_URL=${OPTARG} ;;
        p) PACKAGES_PATH=${OPTARG} ;;
        c) CERT_LOCATION=${OPTARG} ;;
        \?) echo "Unknown option: -${OPTARG}" >&2; usage ;;
        :)  echo "Option -${OPTARG} requires an argument." >&2; usage ;;
    esac
done

# Main
check_requirements
ping_registry || exit 1
check_twine_credentials
publish_packages
release_notes
