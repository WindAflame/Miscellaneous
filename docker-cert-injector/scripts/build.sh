#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

source "${SCRIPT_DIR}/env.sh"
load_env "${PROJECT_DIR}" || exit 0

# ── Validation ────────────────────────────────────────────────────────────────

_validate_required_vars() {
    local errors=0
    local var val
    for var in BASE_IMAGE BASE_IMAGE_TAG FULL_BASE_IMAGE CERT_FILE FULL_OUTPUT_IMAGE; do
        val="${!var:-}"
        if [[ -z "$val" ]]; then
            echo "ERROR: '${var}' is not set in .env" >&2
            errors=1
        fi
    done
    return $errors
}

_check_proxy_vars() {
    local var
    for var in PROXY_USER PROXY_PWD PROXY_HOST; do
        if [[ -z "${!var:-}" ]]; then
            echo "WARN: '${var}' is not set — proxy disabled"
        fi
    done
}

_check_cert() {
    if [[ ! -f "${PROJECT_DIR}/${CERT_FILE}" ]]; then
        echo "ERROR: Certificate '${CERT_FILE}' not found in '${PROJECT_DIR}'" >&2
        echo "       Place your certificate file there and re-run." >&2
        return 1
    fi
}

# ── Proxy URL ─────────────────────────────────────────────────────────────────

_proxy_url() {
    [[ -z "${PROXY_HOST:-}" ]] && return 0
    if [[ -n "${PROXY_USER:-}" && -n "${PROXY_PWD:-}" ]]; then
        echo "http://${PROXY_USER}:${PROXY_PWD}@${PROXY_HOST}"
    else
        echo "http://${PROXY_HOST}"
    fi
}

# ── Log ───────────────────────────────────────────────────────────────────────

_log_build_info() {
    local proxy_display="${PROXY_HOST:-<none>}"
    echo "========================================"
    echo "  docker-cert-injector"
    echo "========================================"
    echo "  Base image  : ${FULL_BASE_IMAGE}"
    echo "  Output image: ${FULL_OUTPUT_IMAGE}"
    echo "  Certificate : ${CERT_FILE}"
    echo "  Proxy host  : ${proxy_display}"
    echo "========================================"
}

# ── Build ─────────────────────────────────────────────────────────────────────

_run_build() {
    local proxy_url
    proxy_url="$(_proxy_url)"

    local -a args=(
        --build-arg "BASE_IMAGE=${FULL_BASE_IMAGE}"
        --build-arg "CERT_FILE=${CERT_FILE}"
        --tag "${FULL_OUTPUT_IMAGE}"
    )

    if [[ -n "$proxy_url" ]]; then
        args+=(
            --build-arg "HTTP_PROXY=${proxy_url}"
            --build-arg "HTTPS_PROXY=${proxy_url}"
        )
    fi

    docker build "${args[@]}" "${PROJECT_DIR}"
}

# ── Main ──────────────────────────────────────────────────────────────────────

_validate_required_vars
_check_proxy_vars
_check_cert
_log_build_info
_run_build
echo "Done: ${FULL_OUTPUT_IMAGE}"
