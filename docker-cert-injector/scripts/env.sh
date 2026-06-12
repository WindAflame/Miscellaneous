#!/usr/bin/env bash

# Generates .env from .env.template if the template exists.
# Prints a message and returns 1 so the caller can exit cleanly.
_generate_env() {
    local env_file="$1"
    local template="$2"

    if [[ ! -f "$template" ]]; then
        echo "ERROR: '.env.template' not found at '${template}'" >&2
        return 1
    fi

    cp "$template" "$env_file"
    echo "INFO: '${env_file}' generated from template — fill in the values and re-run."
    return 1
}

# Loads the .env file for the given project directory.
# Generates it from .env.template first if it does not exist (and returns 1).
load_env() {
    local project_dir="$1"
    local env_file="${project_dir}/.env"
    local template="${project_dir}/.env.template"

    if [[ ! -f "$env_file" ]]; then
        _generate_env "$env_file" "$template"
        return 1
    fi

    # shellcheck source=/dev/null
    source "$env_file"
}
