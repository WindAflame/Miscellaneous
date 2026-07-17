#!/usr/bin/env bash
#
# publish-go.sh — AIR-GAPPED environment.
# Takes the DIRECTORY containing the go-modules-*.tar.gz archive as a
# parameter and pushes the modules to a Go hosted registry that supports
# direct zip upload of the go hosted format.
#
# Usage: REGISTRY_USER=deploy REGISTRY_PASS=xxx ./publish-go.sh /path/to/directory
#
set -e

REGISTRY_URL="${REGISTRY_URL:-https://registry.local}"
REGISTRY_REPO="${REGISTRY_REPO:-go-hosted}"

log() { echo "[push] $*"; }

usage() {
    cat <<EOF
Usage: REGISTRY_USER=... REGISTRY_PASS=... $0 /path/to/directory/containing/the/archive

Pushes the Go modules from an archive (produced by fetch-go.sh) to a Go
hosted registry that supports direct zip upload of the go hosted format.
If multiple go-modules-*.tar.gz archives are present in the directory,
the most recent one is used.

Options:
  -h, --help      Show this help

Environment variables:
  REGISTRY_USER   Registry user                       (required)
  REGISTRY_PASS   Password or user token               (required)
  REGISTRY_URL    Registry base URL                     (default: https://registry.local)
  REGISTRY_REPO   Go hosted repository name             (default: go-hosted)

Example:
  REGISTRY_USER=deploy REGISTRY_PASS=secret \\
  REGISTRY_URL=https://registry.internal.local REGISTRY_REPO=go-hosted \\
  $0 /media/usb/transfer
EOF
}

check_args() {
    case "${1:-}" in
        -h|--help) usage; exit 0 ;;
    esac
    ARCHIVE_DIR="${1:-}"
    if [ -z "${ARCHIVE_DIR}" ] || [ ! -d "${ARCHIVE_DIR}" ]; then
        usage >&2
        exit 1
    fi
    if [ -z "${REGISTRY_USER}" ] || [ -z "${REGISTRY_PASS}" ]; then
        echo "ERROR: REGISTRY_USER and REGISTRY_PASS must be set" >&2
        echo >&2
        usage >&2
        exit 1
    fi
}

find_archive() {
    # Most recent one if several archives are present
    ARCHIVE="$(ls -1t "${ARCHIVE_DIR}"/go-modules-*.tar.gz 2>/dev/null | head -n1)"
    if [ -z "${ARCHIVE}" ]; then
        echo "No go-modules-*.tar.gz archive in ${ARCHIVE_DIR}" >&2
        exit 1
    fi
    log "Archive: ${ARCHIVE}"
    if [ -f "${ARCHIVE}.sha256" ]; then
        (cd "${ARCHIVE_DIR}" && sha256sum -c "$(basename "${ARCHIVE}").sha256")
    fi
}

extract_archive() {
    WORKDIR="$(mktemp -d)"
    trap 'rm -rf "${WORKDIR}"' EXIT
    tar xzf "${ARCHIVE}" -C "${WORKDIR}"
}

module_exists() {
    # Checked via the GOPROXY path: present => already uploaded
    curl -sf -o /dev/null -u "${REGISTRY_USER}:${REGISTRY_PASS}" \
        "${REGISTRY_URL}/repository/${REGISTRY_REPO}/$1/@v/$2.info"
}

upload_module() {
    # PUT the zip (coordinates are read from inside the zip): requires a
    # registry that supports direct upload of the go hosted format.
    curl -sf -o /dev/null -u "${REGISTRY_USER}:${REGISTRY_PASS}" \
        -X PUT --upload-file "$1" \
        "${REGISTRY_URL}/repository/${REGISTRY_REPO}/$2.zip"
}

push_modules() {
    UPLOADED=0; SKIPPED=0; FAILED=0
    for zip in $(find "${WORKDIR}" -type f -name '*.zip' | sort); do
        rel="${zip#"${WORKDIR}"/}"
        module="${rel%%/@v/*}"
        version="$(basename "${zip}" .zip)"

        if module_exists "${module}" "${version}"; then
            SKIPPED=$((SKIPPED + 1))
        elif upload_module "${zip}" "${version}"; then
            log "OK    ${module}@${version}"
            UPLOADED=$((UPLOADED + 1))
        else
            log "FAILED ${module}@${version}"
            FAILED=$((FAILED + 1))
        fi
    done
    log "Uploaded: ${UPLOADED} | Already present: ${SKIPPED} | Failed: ${FAILED}"
    [ "${FAILED}" -eq 0 ]
}

main() {
    check_args "$@"
    find_archive
    extract_archive
    push_modules
    log "Done."
}

main "$@"
