#!/usr/bin/env bash
set -uo pipefail

# fetch-npm.sh — Downloads every resolved tarball referenced in a
# package-lock.json into OUT_DIR and logs the status of each package.
#
# By default this walks the lockfile itself with jq + curl. With --deep,
# it instead delegates to node-tgz-downloader (the "download-tgz" CLI),
# a dedicated tool that walks the full dependency tree with retries and
# tarball validation; its output is reformatted into the same OK|KO|SKIP
# log convention used everywhere else in this repo.
#
# Usage: ./fetch-npm.sh <package-lock.json> [out_dir] [--deep]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <package-lock.json> [out_dir] [--deep]

Downloads every resolved tarball referenced in a package-lock.json into
out_dir (default: out/npm) and logs the status of each package
(OK|KO|SKIP).

Options:
  --deep  Deep fetch: use node-tgz-downloader (the "download-tgz" CLI)
          instead of the built-in jq/curl extraction. If it isn't
          installed, you'll be prompted to install it (npm install -g
          node-tgz-downloader).

Environment (.env or exported):
  OUT_DIR   Output directory   (default: out/npm)
  LOG_FILE  Log file           (default: \$OUT_DIR/npm.log)
  PARALLEL  Parallel downloads (default: 4)
  DEEP      "true" for deep fetch (default: false, same as --deep)
EOF
}

check_args() {
    LOCK_FILE=""
    OUT_DIR="${OUT_DIR:-out/npm}"
    DEEP="${DEEP:-false}"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help) usage; exit 0 ;;
            --deep) DEEP="true"; shift ;;
            *)
                if [[ -z "$LOCK_FILE" ]]; then LOCK_FILE="$1"; else OUT_DIR="$1"; fi
                shift
                ;;
        esac
    done

    if [[ -z "$LOCK_FILE" ]]; then
        usage >&2
        exit 1
    fi
    if [[ ! -f "$LOCK_FILE" ]]; then
        echo "Error: file not found: $LOCK_FILE" >&2
        exit 1
    fi
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/npm.log}"
    PARALLEL="${PARALLEL:-4}"
}

check_requirements() {
    if [[ "$DEEP" == "true" ]]; then
        ensure_node_tgz_downloader
    else
        for cmd in jq curl; do
            command -v "$cmd" &>/dev/null || { echo "Error: $cmd is not installed" >&2; exit 1; }
        done
    fi
}

ensure_node_tgz_downloader() {
    command -v download-tgz &>/dev/null && return 0

    echo "node-tgz-downloader (download-tgz) is required for --deep but is not installed." >&2

    if [[ ! -t 0 ]]; then
        echo "Install it with: npm install -g node-tgz-downloader" >&2
        exit 1
    fi

    command -v npm &>/dev/null || { echo "Error: npm is not installed, cannot install node-tgz-downloader" >&2; exit 1; }

    local reply
    read -r -p "Install it now with 'npm install -g node-tgz-downloader'? [y/N] " reply
    if [[ ! "$reply" =~ ^[Yy]$ ]]; then
        echo "Aborting: node-tgz-downloader is required for --deep." >&2
        exit 1
    fi

    npm install -g node-tgz-downloader || { echo "Error: failed to install node-tgz-downloader" >&2; exit 1; }
    command -v download-tgz &>/dev/null || { echo "Error: download-tgz still not found after install (check your PATH / npm global bin dir)" >&2; exit 1; }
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

download_deep() {
    echo "Deep fetch: delegating to node-tgz-downloader (download-tgz)" | tee -a "$LOG_FILE"

    local raw_output
    raw_output="$(mktemp)"
    download-tgz package-lock "$LOCK_FILE" --directory "$OUT_DIR" --concurrency "$PARALLEL" \
        > "$raw_output" 2>&1
    local exit_code=$?

    # Strip ANSI color codes (colors package) and keep the raw tool output
    # in the log for troubleshooting, alongside our own unified OK|KO|SKIP
    # lines derived from it below.
    sed -E 's/\x1b\[[0-9;]*m//g' "$raw_output" >> "$LOG_FILE"

    local line count url pkg
    while IFS= read -r line; do
        line="$(printf '%s' "$line" | sed -E 's/\x1b\[[0-9;]*m//g')"
        case "$line" in
            "[skipping download]"*)
                pkg="${line#"[skipping download] "}"
                log_status "SKIP" "$(basename "$pkg")"
                ;;
            "[downloaded tgz]"*)
                url="$(grep -oE 'https?://[^[:space:]]+' <<< "$line" | head -1)"
                log_status "OK" "$(basename "$url")"
                ;;
            "[failed download tgz]"*)
                # download-tgz retries internally; only report the final
                # attempt (retry count reaches 0) so each package gets a
                # single KO line instead of one per retry.
                count="$(awk '{print $NF}' <<< "$line")"
                if [[ "$count" == "0" ]]; then
                    url="$(grep -oE 'https?://[^[:space:]]+' <<< "$line" | head -1)"
                    log_status "KO" "$(basename "$url")"
                fi
                ;;
        esac
    done < "$raw_output"

    rm -f "$raw_output"
    return "$exit_code"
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
        done < <(find "$OUT_DIR" -type f -name '*.tgz' -printf '%P\n' | sort)
    } > "$report"
    echo "Rapport : ${report} (${count} paquet(s))"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    if [[ "$DEEP" == "true" ]]; then
        echo "Downloading npm tarballs from ${LOCK_FILE} to ${OUT_DIR}/ (deep, parallel=${PARALLEL})"
        download_deep
    else
        echo "Downloading npm tarballs from ${LOCK_FILE} to ${OUT_DIR}/ (parallel=${PARALLEL})"
        export -f download_package log_status
        export OUT_DIR LOG_FILE
        extract_tarball_urls | xargs -P "$PARALLEL" -I {} bash -c 'download_package "$@"' _ {}
    fi
    write_report
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"
