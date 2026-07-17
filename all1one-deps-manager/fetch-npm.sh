#!/usr/bin/env bash
set -uo pipefail

# fetch-npm.sh — Downloads every resolved tarball referenced in a
# package-lock.json into OUT_DIR and logs the status of each package.
#
# Usage: ./fetch-npm.sh <package-lock.json> [out_dir]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <package-lock.json> [out_dir]

Downloads every resolved tarball referenced in a package-lock.json into
out_dir (default: out/npm) and logs the status of each package
(OK|KO|SKIP).

Environment (.env or exported):
  OUT_DIR   Output directory   (default: out/npm)
  LOG_FILE  Log file           (default: \$OUT_DIR/npm.log)
  PARALLEL  Parallel downloads (default: 4)
EOF
}

check_args() {
    case "${1:-}" in
        -h|--help|"") usage; exit $([[ -z "${1:-}" ]] && echo 1 || echo 0) ;;
    esac
    LOCK_FILE="$1"
    if [[ ! -f "$LOCK_FILE" ]]; then
        echo "Error: file not found: $LOCK_FILE" >&2
        exit 1
    fi
    OUT_DIR="${2:-${OUT_DIR:-out/npm}}"
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/npm.log}"
    PARALLEL="${PARALLEL:-4}"
}

check_requirements() {
    for cmd in jq curl; do
        command -v "$cmd" &>/dev/null || { echo "Error: $cmd is not installed" >&2; exit 1; }
    done
}

setup() {
    mkdir -p "$OUT_DIR"
    : > "$LOG_FILE"
}

log_status() {
    local status="$1" pkg="$2"
    printf '%-5s %s\n' "$status" "$pkg" | tee -a "$LOG_FILE"
}

extract_tarball_urls() {
    jq -r '
        .. | objects
        | select(has("version") and has("resolved"))
        | .resolved
    ' "$LOCK_FILE" | sort -u
}

download_package() {
    local url="$1"
    local file="${OUT_DIR}/$(basename "$url")"

    if [[ -f "$file" ]]; then
        log_status "SKIP" "$(basename "$file")"
        return 0
    fi

    if curl -fsSL "$url" -o "$file"; then
        log_status "OK" "$(basename "$file")"
    else
        rm -f "$file"
        log_status "KO" "$(basename "$file")"
    fi
}

write_report() {
    local report="${OUT_DIR}/report.txt" count=0
    {
        echo "Rapport de livraison — npm"
        echo "Date : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "Paquets présents dans ${OUT_DIR} :"
        while IFS= read -r f; do
            echo "  ${f}"
            count=$((count + 1))
        done < <(find "$OUT_DIR" -maxdepth 1 -type f -name '*.tgz' -printf '%f\n' | sort)
    } > "$report"
    echo "Rapport : ${report} (${count} paquet(s))"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Downloading npm tarballs from ${LOCK_FILE} to ${OUT_DIR}/ (parallel=${PARALLEL})"
    export -f download_package log_status
    export OUT_DIR LOG_FILE
    extract_tarball_urls | xargs -P "$PARALLEL" -I {} bash -c 'download_package "$@"' _ {}
    write_report
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"
