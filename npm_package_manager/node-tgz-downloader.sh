#!/bin/bash
set -uo pipefail

LOCK=${1:-package-lock.json}
OUT=${2:-tarballs}
LOG_FILE=${LOG_FILE:-download.log}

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
    echo "  LOG_FILE  Log file path (default: download.log)"
    exit 0
}

check_requirements() {
    # Check if download-tgz is installed
    if ! command -v download-tgz &> /dev/null; then
        echo "Error: download-tgz (node-tgz-downloader) is not installed"
        echo "Install it with: npm install -g node-tgz-downloader"
        exit 1
    fi

    # Check if package-lock.json exists
    if [ ! -f "$LOCK" ]; then
        echo "Error: $LOCK not found"
        echo "Please provide a valid package-lock.json path"
        echo "Usage: $0 [path_to_package-lock.json] [output_directory]"
        exit 1
    fi

    # Check if package-lock.json is readable
    if [ ! -r "$LOCK" ]; then
        echo "Error: Cannot read $LOCK"
        echo "Please check your permissions"
        exit 1
    fi

    # Create output directory if it doesn't exist
    if [ ! -d "$OUT" ]; then
        mkdir -p "$OUT"
        if [ $? -ne 0 ]; then
            echo "Error: Cannot create output directory $OUT"
            exit 1
        fi
    fi

    # Check if output directory is writable
    if [ ! -w "$OUT" ]; then
        echo "Error: Cannot write to output directory $OUT"
        echo "Please check your permissions"
        exit 1
    fi

    echo "All requirements met."
    echo "Package lock file: $LOCK"
    echo "Output directory: $OUT"
    echo ""
}

download_tarballs() {
    # Initialize log file
    > "$LOG_FILE"

    echo "Starting tarball download..."
    echo "======================================"

    echo "Processing packages from $LOCK"
    echo ""

    # Run download-tgz and capture output
    if download-tgz package-lock "$LOCK" --directory "$OUT" 2>&1 | tee -a "$LOG_FILE"; then
        echo "Download process completed"

        # Count downloaded tarballs
        DOWNLOADED_COUNT=$(find "$OUT" -type f -name "*.tgz" 2>/dev/null | wc -l)
    else
        echo "[ERROR] Download process failed"
        ERROR_COUNT=1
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
download_tarballs
generate_summary
