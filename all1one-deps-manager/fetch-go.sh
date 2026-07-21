#!/usr/bin/env bash
set -uo pipefail

# fetch-go.sh — Downloads every module referenced by a go.mod (direct +
# transitive), packages them into a tar.gz + sha256 in OUT_DIR, and logs
# the status of each module.
#
# Usage: ./fetch-go.sh <go.mod> [out_dir]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <go.mod> [out_dir]

Downloads every module referenced by a go.mod (direct + transitive),
packages them into a tar.gz with a sha256 checksum in out_dir
(default: out/go), and logs the status of each module (OK|KO|SKIP).

Environment (.env or exported):
  OUT_DIR  Output directory (default: out/go)
  LOG_FILE Log file         (default: \$OUT_DIR/go.log)
  GOPROXY  Go module proxy  (default: https://proxy.golang.org,direct)
EOF
}

check_args() {
    case "${1:-}" in
        -h|--help|"") usage; exit $([[ -z "${1:-}" ]] && echo 1 || echo 0) ;;
    esac
    GO_MOD_FILE="$1"
    if [[ ! -f "$GO_MOD_FILE" ]]; then
        echo "Error: file not found: $GO_MOD_FILE" >&2
        exit 1
    fi
    PROJECT_DIR="$(cd "$(dirname "$GO_MOD_FILE")" && pwd)"
    OUT_DIR="${2:-${OUT_DIR:-out/go}}"
    mkdir -p "$OUT_DIR"
    OUT_DIR="$(cd "$OUT_DIR" && pwd)"
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/go.log}"
}

check_requirements() {
    command -v go &>/dev/null || { echo "Error: go is not installed" >&2; exit 1; }
}

setup() {
    mkdir -p "$OUT_DIR"
    : > "$LOG_FILE"
    export GOPROXY="${GOPROXY:-https://proxy.golang.org,direct}"
    export GOMODCACHE="${OUT_DIR}/gomodcache"
    mkdir -p "$GOMODCACHE"
    DOWNLOAD_DIR="${GOMODCACHE}/cache/download"
}

log_status() {
    local status="$1" module="$2"
    printf '%-5s %s\n' "$status" "$module" | tee -a "$LOG_FILE"
}

list_modules() {
    (cd "$PROJECT_DIR" && go list -m -f '{{if not .Main}}{{.Path}}@{{.Version}}{{end}}' all) 2>> "$LOG_FILE"
}

# Reproduces Go's module-cache path escaping: every uppercase letter is
# encoded as "!" + its lowercase form (module paths are case-sensitive but
# the on-disk cache must stay usable on case-insensitive filesystems).
go_escape_path() {
    local input="$1" out="" c
    for (( i=0; i<${#input}; i++ )); do
        c="${input:i:1}"
        if [[ "$c" =~ [A-Z] ]]; then
            out+="!${c,,}"
        else
            out+="$c"
        fi
    done
    echo "$out"
}

already_downloaded() {
    local module="$1" path version escaped
    path="${module%@*}"
    version="${module##*@}"
    escaped="$(go_escape_path "$path")"
    [[ -f "${DOWNLOAD_DIR}/${escaped}/@v/${version}.zip" ]]
}

download_module() {
    local module="$1"

    if already_downloaded "$module"; then
        log_status "SKIP" "$module"
        return 0
    fi

    if (cd "$PROJECT_DIR" && go mod download "${module%@*}") &>> "$LOG_FILE"; then
        log_status "OK" "$module"
    else
        log_status "KO" "$module"
    fi
}

create_archive() {
    local archive="${OUT_DIR}/go-modules-$(date +%Y%m%d-%H%M%S).tar.gz"
    tar czf "$archive" -C "$DOWNLOAD_DIR" --exclude='lock' --exclude='*.lock' --exclude='sumdb' .
    (cd "$OUT_DIR" && sha256sum "$(basename "$archive")" > "$(basename "$archive").sha256")
    echo "Archive:  ${archive}"
    echo "Checksum: ${archive}.sha256"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Downloading Go modules from ${GO_MOD_FILE} to ${OUT_DIR}/"
    while IFS= read -r module; do
        [[ -z "$module" ]] && continue
        download_module "$module"
    done < <(list_modules)
    create_archive
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"
