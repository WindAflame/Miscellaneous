#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

ENV_FILE="${PROJECT_DIR}/.env"
ENV_TEMPLATE="${PROJECT_DIR}/.env.template"

if [[ ! -f "$ENV_FILE" ]]; then
    if [[ ! -f "$ENV_TEMPLATE" ]]; then
        echo "ERROR: Neither .env nor .env.template found in ${PROJECT_DIR}" >&2
        exit 1
    fi
    echo "Generating .env from .env.template..."
    cp "$ENV_TEMPLATE" "$ENV_FILE"
fi

# shellcheck source=/dev/null
source "$ENV_FILE"
