#!/usr/bin/env bash
set -uo pipefail

# fetch-vscode.sh — Downloads VS Code extensions (.vsix) from the
# Marketplace into OUT_DIR and logs the status of each extension.
#
# Usage: ./fetch-vscode.sh <extensions.txt> [out_dir] [--force-update] [--vscode-version <x.y.z>]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
API_URL="https://marketplace.visualstudio.com/_apis/public/gallery/extensionquery"
# IncludeVersions | IncludeFiles | IncludeVersionProperties | IncludeAssetUri
QUERY_FLAGS=147

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <extensions.txt> [out_dir] [--force-update] [--vscode-version <x.y.z>]

Downloads VS Code extensions listed in extensions.txt (one per line, as
"publisher.name" or "publisher.name@x.y.z") into out_dir
(default: out/vscode-extensions) and logs the status of each extension
(OK|KO|SKIP).

By default a pinned "@x.y.z" is downloaded as-is (lockfile semantics).
Lines without a version, or every line when --force-update is set,
resolve to the newest version available.

Options:
  --force-update           Ignore pinned versions, always re-resolve the
                            newest available version.
  --vscode-version <x.y.z> Only resolve versions whose "engines.vscode"
                            requirement is satisfied by this VS Code
                            version (checked via the marketplace engine
                            property, ignored for pinned versions).

Environment (.env or exported, overridden by the flags above):
  OUT_DIR         Output directory       (default: out/vscode-extensions)
  LOG_FILE        Log file               (default: \$OUT_DIR/vscode.log)
  FORCE_UPDATE    "true" to force update (default: false)
  VSCODE_VERSION  Target VS Code version (optional)
EOF
}

check_args() {
    EXTENSIONS_FILE=""
    OUT_DIR="${OUT_DIR:-out/vscode-extensions}"
    FORCE_UPDATE="${FORCE_UPDATE:-false}"
    VSCODE_VERSION="${VSCODE_VERSION:-}"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help) usage; exit 0 ;;
            --force-update) FORCE_UPDATE="true"; shift ;;
            --vscode-version) VSCODE_VERSION="${2:-}"; shift 2 ;;
            --vscode-version=*) VSCODE_VERSION="${1#*=}"; shift ;;
            *)
                if [[ -z "$EXTENSIONS_FILE" ]]; then EXTENSIONS_FILE="$1"; else OUT_DIR="$1"; fi
                shift
                ;;
        esac
    done

    if [[ -z "$EXTENSIONS_FILE" ]]; then
        usage >&2
        exit 1
    fi
    if [[ ! -f "$EXTENSIONS_FILE" ]]; then
        echo "Error: file not found: $EXTENSIONS_FILE" >&2
        exit 1
    fi
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/vscode.log}"
}

check_requirements() {
    for cmd in curl jq; do
        command -v "$cmd" &>/dev/null || { echo "Error: $cmd is not installed" >&2; exit 1; }
    done
}

setup() {
    mkdir -p "$OUT_DIR"
    : > "$LOG_FILE"
}

log_status() {
    local status="$1" ext="$2"
    printf '%-5s %s\n' "$status" "$ext" | tee -a "$LOG_FILE"
}

parse_line() {
    local line="$1"
    EXT_ID="${line%%@*}"
    PINNED_VERSION=""
    [[ "$line" == *"@"* ]] && PINNED_VERSION="${line#*@}"
    PUBLISHER="${EXT_ID%%.*}"
    EXT_NAME="${EXT_ID#*.}"
}

# TSV "version<TAB>engine" for every published version, newest first.
query_versions() {
    local ext_id="$1" body
    body=$(printf '{"filters":[{"criteria":[{"filterType":7,"value":"%s"}]}],"flags":%d}' "$ext_id" "$QUERY_FLAGS")
    curl -fsSL -X POST "$API_URL" \
        -H "Content-Type: application/json" \
        -H "Accept: application/json;api-version=3.0-preview.1" \
        -d "$body" 2>>"$LOG_FILE" \
    | jq -r '.results[0].extensions[0].versions[]? |
        [.version, ((.properties[]? | select(.key=="Microsoft.VisualStudio.Code.Engine") | .value) // "*")]
        | @tsv' 2>>"$LOG_FILE" \
    | sort -t $'\t' -k1,1 -Vr
}

# Extracts the lower bound of an engine range like "^1.75.0" or ">=1.60.0".
engine_min_version() {
    local engine="$1"
    if [[ -z "$engine" || "$engine" == "*" ]]; then
        echo "0.0.0"
        return
    fi
    grep -oE '[0-9]+\.[0-9]+(\.[0-9]+)?' <<< "$engine" | head -1
}

version_ge() {
    [[ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | tail -1)" == "$1" ]]
}

# Prints the resolved version to stdout, or nothing if none could be resolved.
resolve_version() {
    local ext_id="$1" pinned="$2"

    if [[ -n "$pinned" && "$FORCE_UPDATE" != "true" ]]; then
        echo "$pinned"
        return 0
    fi

    local versions version engine min
    versions="$(query_versions "$ext_id")"
    [[ -z "$versions" ]] && return 1

    if [[ -z "$VSCODE_VERSION" ]]; then
        head -1 <<< "$versions" | cut -f1
        return 0
    fi

    while IFS=$'\t' read -r version engine; do
        min="$(engine_min_version "$engine")"
        if version_ge "$VSCODE_VERSION" "$min"; then
            echo "$version"
            return 0
        fi
    done <<< "$versions"

    return 1
}

download_url() {
    echo "https://marketplace.visualstudio.com/_apis/public/gallery/publishers/${1}/vsextensions/${2}/${3}/vspackage"
}

download_extension() {
    local line="$1"
    parse_line "$line"

    local version
    if ! version="$(resolve_version "${PUBLISHER}.${EXT_NAME}" "$PINNED_VERSION")" || [[ -z "$version" ]]; then
        log_status "KO" "${EXT_ID} (no compatible version found)"
        return 1
    fi

    local file="${OUT_DIR}/${PUBLISHER}.${EXT_NAME}-${version}.vsix"
    if [[ -f "$file" ]]; then
        log_status "SKIP" "${EXT_ID}@${version}"
        return 0
    fi

    if curl -fsSL "$(download_url "$PUBLISHER" "$EXT_NAME" "$version")" -o "$file"; then
        log_status "OK" "${EXT_ID}@${version}"
    else
        rm -f "$file"
        log_status "KO" "${EXT_ID}@${version}"
    fi
}

write_report() {
    local report="${OUT_DIR}/report.txt" count=0
    {
        echo "Rapport de livraison — vscode"
        echo "Date : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "Extensions présentes dans ${OUT_DIR} :"
        while IFS= read -r f; do
            echo "  ${f}"
            count=$((count + 1))
        done < <(find "$OUT_DIR" -maxdepth 1 -type f -name '*.vsix' -printf '%f\n' | sort)
    } > "$report"
    echo "Rapport : ${report} (${count} extension(s))"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Downloading VS Code extensions from ${EXTENSIONS_FILE} to ${OUT_DIR}/"
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="$(echo "$line" | tr -d '[:space:]')"
        [[ -z "$line" || "$line" == \#* ]] && continue
        download_extension "$line"
    done < "$EXTENSIONS_FILE"
    write_report
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"