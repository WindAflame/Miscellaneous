#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

source "${SCRIPT_DIR}/env.sh"

errors=0
[[ -z "${BASE_IMAGE:-}"     ]] && echo "ERROR: BASE_IMAGE is not set in .env"     >&2 && errors=1
[[ -z "${BASE_IMAGE_TAG:-}" ]] && echo "ERROR: BASE_IMAGE_TAG is not set in .env" >&2 && errors=1
[[ -z "${CERT_FILE:-}"      ]] && echo "ERROR: CERT_FILE is not set in .env"      >&2 && errors=1
[[ $errors -eq 1 ]] && exit 1

if [[ ! -f "${PROJECT_DIR}/${CERT_FILE}" ]]; then
    echo "ERROR: Certificate file '${CERT_FILE}' not found in ${PROJECT_DIR}" >&2
    exit 1
fi

echo "Building image '${OUTPUT_TAG}' from base '${FULL_BASE_IMAGE}'..."

docker build \
    --build-arg BASE_IMAGE="${FULL_BASE_IMAGE}" \
    --build-arg CERT_FILE="${CERT_FILE}" \
    --tag "${OUTPUT_TAG}" \
    "${PROJECT_DIR}"

echo "Done: ${OUTPUT_TAG}"
