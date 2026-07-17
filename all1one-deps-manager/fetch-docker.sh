#!/usr/bin/env bash
set -uo pipefail

# fetch-docker.sh — Pulls every image listed in a text file (one image per
# line) and saves it as a tar archive in OUT_DIR, logging each image's status.
#
# Usage: ./fetch-docker.sh <images.txt> [out_dir] [--force-update]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <images.txt> [out_dir] [--force-update]

Pulls every image listed in images.txt (one image per line, e.g.
"nginx:1.27" or "ghcr.io/org/app:tag") and saves it as a tar archive
into out_dir (default: out/docker). Logs the status of each image
(OK|KO|SKIP).

By default an image is skipped if its tar already exists in out_dir.
With --force-update, it is always re-pulled and re-saved, which is
useful to refresh a mutable tag (e.g. "latest") that may have moved
upstream since the last run — the tag itself is taken as-is from
images.txt, this does not try to guess or resolve tag variants.

Options:
  --force-update  Always re-pull and re-save, even if the tar already
                   exists in out_dir.

Environment (.env or exported, overridden by the flag above):
  OUT_DIR       Output directory                  (default: out/docker)
  LOG_FILE      Log file                          (default: \$OUT_DIR/docker.log)
  PLATFORM      Target platform for "docker pull" (optional, e.g. linux/amd64)
  FORCE_UPDATE  "true" to force update             (default: false)
EOF
}

check_args() {
    IMAGES_FILE=""
    OUT_DIR="${OUT_DIR:-out/docker}"
    FORCE_UPDATE="${FORCE_UPDATE:-false}"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help) usage; exit 0 ;;
            --force-update) FORCE_UPDATE="true"; shift ;;
            *)
                if [[ -z "$IMAGES_FILE" ]]; then IMAGES_FILE="$1"; else OUT_DIR="$1"; fi
                shift
                ;;
        esac
    done

    if [[ -z "$IMAGES_FILE" ]]; then
        usage >&2
        exit 1
    fi
    if [[ ! -f "$IMAGES_FILE" ]]; then
        echo "Error: file not found: $IMAGES_FILE" >&2
        exit 1
    fi
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/docker.log}"
}

check_requirements() {
    command -v docker &>/dev/null || { echo "Error: docker is not installed" >&2; exit 1; }
}

setup() {
    mkdir -p "$OUT_DIR"
    : > "$LOG_FILE"
}

log_status() {
    local status="$1" image="$2"
    printf '%-5s %s\n' "$status" "$image" | tee -a "$LOG_FILE"
}

image_to_filename() {
    echo "$1" | tr '/:' '__'
}

download_image() {
    local image="$1"
    local file="${OUT_DIR}/$(image_to_filename "$image").tar"

    if [[ -f "$file" && "$FORCE_UPDATE" != "true" ]]; then
        log_status "SKIP" "$image"
        return 0
    fi

    local pull_args=(pull)
    [[ -n "${PLATFORM:-}" ]] && pull_args+=(--platform "$PLATFORM")
    pull_args+=("$image")

    if docker "${pull_args[@]}" &>> "$LOG_FILE" && docker save -o "$file" "$image" &>> "$LOG_FILE"; then
        log_status "OK" "$image"
    else
        rm -f "$file"
        log_status "KO" "$image"
    fi
}

write_report() {
    local report="${OUT_DIR}/report.txt" count=0
    {
        echo "Rapport de livraison — docker"
        echo "Date : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "Images présentes dans ${OUT_DIR} :"
        while IFS= read -r f; do
            echo "  ${f}"
            count=$((count + 1))
        done < <(find "$OUT_DIR" -maxdepth 1 -type f -name '*.tar' -printf '%f\n' | sort)
    } > "$report"
    echo "Rapport : ${report} (${count} image(s))"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Downloading docker images from ${IMAGES_FILE} to ${OUT_DIR}/"
    while IFS= read -r image || [[ -n "$image" ]]; do
        [[ -z "$image" || "$image" =~ ^[[:space:]]*# ]] && continue
        download_image "$image"
    done < "$IMAGES_FILE"
    write_report
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"
