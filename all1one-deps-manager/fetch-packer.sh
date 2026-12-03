#!/usr/bin/env bash
set -uo pipefail

# fetch-packer.sh — Installs Packer plugins into a standalone plugin
# directory (OUT_DIR/plugins, same layout as ~/.config/packer/plugins) so it
# can be copied as-is into an airgapped environment, and logs the status of
# each plugin.
#
# Input is either a plain list (plugins.txt) or a Packer template
# (*.pkr.hcl) whose "required_plugins" block is resolved by "packer init".
#
# Usage: ./fetch-packer.sh <plugins.txt|template.pkr.hcl> [out_dir] [--force-update]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <plugins.txt|template.pkr.hcl> [out_dir] [--force-update]

Installs Packer plugins into out_dir/plugins (default: out/packer/plugins),
a directory laid out exactly like Packer's own plugin directory, and logs
the status of each plugin (OK|KO|SKIP).

Input formats:
  plugins.txt   One plugin per line, "<source> [version]", e.g.
                  github.com/hashicorp/amazon 1.8.4
                  github.com/hashicorp/docker@v1.1.5
                  github.com/hashicorp/qemu          (latest)
                A pinned version is installed as-is (lockfile semantics);
                a line without version resolves to the newest release.
  *.pkr.hcl     A Packer template: its "required_plugins" constraints are
                resolved by "packer init" (Packer has no lockfile, the
                template is the source of truth).

Plugins are installed for the platform of the machine running this script
(Packer limitation): run it on the same OS/arch as the airgapped target.

Options:
  --force-update  plugins.txt: ignore pinned versions, install the newest.
                  *.pkr.hcl:   run "packer init -upgrade".

Environment (.env or exported, overridden by the flag above):
  OUT_DIR       Output directory                  (default: out/packer)
  LOG_FILE      Log file                          (default: \$OUT_DIR/packer.log)
  FORCE_UPDATE  "true" to force update            (default: false)
  GITHUB_TOKEN  Token for the GitHub API, avoids rate limiting (optional)

Airgapped side: copy out_dir/plugins to ~/.config/packer/plugins, or
export PACKER_PLUGIN_PATH=/path/to/plugins.
EOF
}

check_args() {
    INPUT_FILE=""
    OUT_DIR="${OUT_DIR:-out/packer}"
    FORCE_UPDATE="${FORCE_UPDATE:-false}"

    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help) usage; exit 0 ;;
            --force-update) FORCE_UPDATE="true"; shift ;;
            *)
                if [[ -z "$INPUT_FILE" ]]; then INPUT_FILE="$1"; else OUT_DIR="$1"; fi
                shift
                ;;
        esac
    done

    if [[ -z "$INPUT_FILE" ]]; then
        usage >&2
        exit 1
    fi
    if [[ ! -f "$INPUT_FILE" ]]; then
        echo "Error: file not found: $INPUT_FILE" >&2
        exit 1
    fi
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/packer.log}"
}

check_requirements() {
    command -v packer &>/dev/null || { echo "Error: packer is not installed" >&2; exit 1; }
}

setup() {
    mkdir -p "$OUT_DIR"
    OUT_DIR="$(cd "$OUT_DIR" && pwd)"
    : > "$LOG_FILE"
    export PACKER_PLUGIN_PATH="${OUT_DIR}/plugins"
    mkdir -p "$PACKER_PLUGIN_PATH"
    # No "your Packer is out of date" noise in the log.
    export CHECKPOINT_DISABLE=1
}

log_status() {
    local status="$1" plugin="$2"
    printf '%-5s %s\n' "$status" "$plugin" | tee -a "$LOG_FILE"
}

strip_ansi() {
    sed -E 's/\x1b\[[0-9;]*m//g'
}

# "github.com/hashicorp/amazon" -> "amazon"
plugin_short_name() {
    echo "${1##*/}"
}

already_installed() {
    local source="$1" version="$2"
    compgen -G "${PACKER_PLUGIN_PATH}/${source}/packer-plugin-$(plugin_short_name "$source")_v${version}_*" > /dev/null 2>&1
}

# Parses "<source> [version]" or "<source>@<version>", strips a leading "v".
parse_line() {
    local line="$1"
    line="${line/@/ }"
    read -r SOURCE VERSION _ <<< "$line"
    VERSION="${VERSION:-}"
    VERSION="${VERSION#v}"
}

install_plugin() {
    local source="$1" version="$2"

    [[ "$FORCE_UPDATE" == "true" ]] && version=""

    if [[ -n "$version" ]] && already_installed "$source" "$version"; then
        log_status "SKIP" "${source}@${version}"
        return 0
    fi

    local args=(plugins install "$source")
    [[ -n "$version" ]] && args+=("$version")

    local output installed
    output="$(packer "${args[@]}" 2>&1 | strip_ansi)"
    local rc=$?
    echo "$output" >> "$LOG_FILE"

    # "Installed plugin github.com/x/y v1.2.3 in ..."
    installed="$(grep -oE '^Installed plugin [^ ]+ v[^ ]+' <<< "$output" | awk '{print $4}' | head -1)"
    if [[ $rc -eq 0 && -n "$installed" ]]; then
        log_status "OK" "${source}@${installed#v}"
    elif [[ $rc -eq 0 ]] || grep -qi 'already installed' <<< "$output"; then
        # Latest version requested but already present in PACKER_PLUGIN_PATH.
        log_status "SKIP" "${source}${version:+@${version}}"
    else
        log_status "KO" "${source}${version:+@${version}}"
    fi
}

fetch_from_list() {
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%%#*}"
        [[ -z "${line//[[:space:]]/}" ]] && continue
        parse_line "$line"
        install_plugin "$SOURCE" "$VERSION"
    done < "$INPUT_FILE"
}

fetch_from_template() {
    local args=(init)
    [[ "$FORCE_UPDATE" == "true" ]] && args+=(-upgrade)
    args+=("$INPUT_FILE")

    local output
    output="$(packer "${args[@]}" 2>&1 | strip_ansi)"
    local rc=$?
    echo "$output" >> "$LOG_FILE"

    local line
    while IFS= read -r line; do
        log_status "OK" "$(awk '{print $3 "@" substr($4, 2)}' <<< "$line")"
    done < <(grep -E '^Installed plugin ' <<< "$output")

    if [[ $rc -ne 0 ]]; then
        log_status "KO" "packer init ${INPUT_FILE} (see ${LOG_FILE})"
    elif ! grep -qE '^Installed plugin ' <<< "$output"; then
        log_status "SKIP" "${INPUT_FILE} (all required plugins already installed)"
    fi
}

write_report() {
    local report="${OUT_DIR}/report.txt" count=0
    {
        echo "Rapport de livraison — packer"
        echo "Date : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "Plugins présents dans ${PACKER_PLUGIN_PATH} :"
        while IFS= read -r f; do
            echo "  ${f}"
            count=$((count + 1))
        done < <(find "$PACKER_PLUGIN_PATH" -type f -name 'packer-plugin-*' ! -name '*_SHA256SUM' -printf '%P\n' | sort)
    } > "$report"
    echo "Rapport : ${report} (${count} plugin(s))"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Installing Packer plugins from ${INPUT_FILE} to ${PACKER_PLUGIN_PATH}/"
    if [[ "$INPUT_FILE" == *.pkr.hcl ]]; then
        fetch_from_template
    else
        fetch_from_list
    fi
    write_report
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"
