#!/bin/bash
set -uo pipefail

LOCK=${1:-package-lock.json}
OUT=${2:-tarballs}
LOG_FILE=${LOG_FILE:-download.log}
PARALLEL=${PARALLEL:-4}

# Counters
DOWNLOADED_COUNT=0
ERROR_COUNT=0

usage() {
    echo "Usage: $(basename "$0") [LOCK] [OUT]"
    echo ""
    echo "Arguments:"
    echo "  LOCK  Path to package-lock.json (default: package-lock.json)"
    echo "  OUT   Output directory for tarballs (default: tarballs)"
    echo ""
    echo "Environment:"
    echo "  PARALLEL  Number of parallel downloads (default: 4)"
    echo "  LOG_FILE  Log file path (default: download.log)"
    exit 0
}

check_requirements() {
    check_commands
    check_package_lock
    check_output_directory
    echo "All requirements met."
    echo "Package lock file: $LOCK"
    echo "Output directory: $OUT"
    echo ""
}

check_commands() {    
    for cmd in jq curl; do
        if ! command -v "$cmd" &> /dev/null; then
            echo "Error: $cmd is not installed" >&2
            echo "Please install $cmd and try again" >&2
            exit 1
        fi
    done
}

check_package_lock() { 
    LOCK=$(normalize_path "$LOCK")

    if [ ! -f "$LOCK" ]; then
        echo "Error: $LOCK not found" >&2
        exit 1
    fi
    if [ ! -r "$LOCK" ]; then
        echo "Error: Cannot read $LOCK" >&2
        exit 1
    fi
}

check_output_directory() {    
    OUT=$(normalize_path "$OUT")

    if [ ! -d "$OUT" ]; then
        mkdir -p "$OUT"
        if [ $? -ne 0 ]; then
            echo "Error: Cannot create output directory $OUT"
            exit 1
        fi
    fi
    if [ ! -w "$OUT" ]; then
        echo "Error: Cannot write to output directory $OUT"
        echo "Please check your permissions"
        exit 1
    fi
}

download_file() {
    local url="$1"
    local fn="$OUT/$(basename "$url")"

    # Skip if file already exists
    if [[ -f "$fn" ]]; then
        echo "[SKIP] $(basename "$fn")" | tee -a "$LOG_FILE"
        return 0
    fi

    echo "[GET] $(basename "$fn")" | tee -a "$LOG_FILE"
    if curl -fsL "$url" -o "$fn"; then
        echo "[OK] $(basename "$fn")" | tee -a "$LOG_FILE"
        (( DOWNLOADED_COUNT ++)) || true
    else
        echo "[FAIL] $(basename "$fn")" | tee -a "$LOG_FILE" >&2
        (( ERROR_COUNT ++)) || true
        rm -f "$fn"
        return 1
    fi
}

extract_and_download() {
    jq -r '
        .. | objects
        | select(has("version") and has("resolved"))
        | .resolved
    ' "$LOCK" | sort -u | xargs -P "$PARALLEL" -I {} bash -c 'download_file "{}"'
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

generate_summary() {    
    echo ""
    echo "======================================"
    echo "Summary:"
    echo "  - Downloaded: $DOWNLOADED_COUNT tarballs"
    echo "  - Location: $OUT"
    if [ $ERROR_COUNT -gt 0 ]; then
        echo "  - Errors: $ERROR_COUNT"
    fi
    echo "  - Detailed logs: $LOG_FILE"
    echo "======================================"
}

# Main
[[ "${1:-}" == "-h" || "${1:-}" == "--help" ]] && usage
check_requirements

echo "Downloading tarballs from $LOCK to $OUT/ with $PARALLEL parallel jobs..."
echo "======================================"
: > "$LOG_FILE"
export -f download_file
export OUT LOG_FILE
extract_and_download
generate_summary
