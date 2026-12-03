#!/usr/bin/env bash
set -uo pipefail

# fetch-ansible.sh — Downloads Ansible Galaxy collections (and their
# dependencies) as tarballs into OUT_DIR, generates a requirements.yml
# pointing at them for an offline install, and logs the status of each
# collection.
#
# Usage: ./fetch-ansible.sh <requirements.yml|collections.txt> [out_dir] [--force-update]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <requirements.yml|collections.txt> [out_dir] [--force-update]

Downloads Ansible collections (with their dependencies) as .tar.gz into
out_dir (default: out/ansible), writes out_dir/requirements.yml listing
every downloaded tarball, and logs the status of each collection
(OK|KO|SKIP).

Input formats:
  requirements.yml  Native ansible-galaxy file (preferred): the
                    "collections" list, entries as a plain name or as
                    {name, version, source, type}. Roles are ignored
                    (ansible-galaxy cannot download roles offline).
  collections.txt   One collection per line, "<namespace.name> [version]":
                      community.general 9.0.0
                      amazon.aws==8.1.0
                      ansible.posix:>=1.5.0
                      kubernetes.core               (latest)

An exact version is downloaded as-is (lockfile semantics) and skipped if
already present; a range or a missing version resolves to the newest
matching release.

Options:
  --force-update  Ignore versions, always download the newest release.

Environment (.env or exported, overridden by the flag above):
  OUT_DIR        Output directory                       (default: out/ansible)
  LOG_FILE       Log file                               (default: \$OUT_DIR/ansible.log)
  FORCE_UPDATE   "true" to force update                 (default: false)
  GALAXY_SERVER  Galaxy / Automation Hub URL            (optional)
  GALAXY_EXTRA_ARGS  Extra args for "ansible-galaxy collection download"
                     (optional, e.g. "--no-deps" or "--pre")

Airgapped side:
  cd out_dir && ansible-galaxy collection install -r requirements.yml
EOF
}

check_args() {
    INPUT_FILE=""
    OUT_DIR="${OUT_DIR:-out/ansible}"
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
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/ansible.log}"
}

check_requirements() {
    command -v ansible-galaxy &>/dev/null || { echo "Error: ansible-galaxy is not installed" >&2; exit 1; }
    if is_yaml_input; then
        python3 -c 'import yaml' &>/dev/null \
            || { echo "Error: python3 with PyYAML is required to read ${INPUT_FILE} (pip install pyyaml)" >&2; exit 1; }
    fi
}

setup() {
    mkdir -p "$OUT_DIR"
    OUT_DIR="$(cd "$OUT_DIR" && pwd)"
    : > "$LOG_FILE"
    WORK_DIR="$(mktemp -d)"
    trap 'rm -rf "$WORK_DIR"' EXIT
}

log_status() {
    local status="$1" collection="$2"
    printf '%-5s %s\n' "$status" "$collection" | tee -a "$LOG_FILE"
}

is_yaml_input() {
    [[ "$INPUT_FILE" == *.yml || "$INPUT_FILE" == *.yaml ]]
}

# Emits one "name<US>version<US>source<US>type" line per collection (US =
# \x1f unit separator: a tab would collapse empty fields when read back).
list_from_yaml() {
    python3 - "$INPUT_FILE" <<'PY'
import sys
import yaml

with open(sys.argv[1], encoding="utf-8") as f:
    data = yaml.safe_load(f) or {}

# Old-style requirements.yml is a bare list of roles: nothing to do.
entries = data.get("collections", []) if isinstance(data, dict) else []
for e in entries:
    if isinstance(e, str):
        e = {"name": e}
    print("\x1f".join(str(e.get(k) or "") for k in ("name", "version", "source", "type")))
PY
}

# "ns.name 1.2.3" | "ns.name==1.2.3" | "ns.name:>=1.2" | "ns.name"
list_from_txt() {
    local line name version
    while IFS= read -r line || [[ -n "$line" ]]; do
        line="${line%%#*}"
        line="${line//[[:space:]]/ }"
        [[ -z "${line// /}" ]] && continue
        if [[ "$line" =~ ^[[:space:]]*([A-Za-z0-9_]+\.[A-Za-z0-9_]+)[[:space:]:]*(.*)$ ]]; then
            name="${BASH_REMATCH[1]}"
            version="${BASH_REMATCH[2]// /}"
        else
            name="${line// /}"; version=""
        fi
        printf '%s\x1f%s\x1f\x1f\n' "$name" "$version"
    done < "$INPUT_FILE"
}

list_collections() {
    if is_yaml_input; then list_from_yaml; else list_from_txt; fi
}

# Exact pin: "1.2.3" or "==1.2.3" -> "1.2.3", anything else -> "".
exact_version() {
    local v="$1"
    v="${v#==}"
    [[ "$v" =~ ^[0-9][0-9A-Za-z.+-]*$ ]] && echo "$v"
}

# Builds the ansible-galaxy CLI requirement for one entry.
build_spec() {
    local name="$1" version="$2" type="$3"
    case "$type" in
        git) echo "${name}${version:+,${version}}" ;;
        url|file|dir|subdirs) echo "$name" ;;
        *)
            if [[ -z "$version" || "$version" == "*" ]]; then
                echo "$name"
            elif [[ "$version" =~ ^[0-9] ]]; then
                echo "${name}:==${version}"
            else
                echo "${name}:${version}"
            fi
            ;;
    esac
}

download_collection() {
    local name="$1" version="$2" source="$3" type="$4"
    local label="${name}${version:+ ${version}}"

    [[ "$FORCE_UPDATE" == "true" && "$type" != "git" ]] && version=""

    local pinned
    pinned="$(exact_version "$version")"
    if [[ -n "$pinned" && ( -z "$type" || "$type" == "galaxy" ) ]]; then
        if [[ -f "${OUT_DIR}/${name/./-}-${pinned}.tar.gz" ]]; then
            log_status "SKIP" "$label"
            return 0
        fi
    fi

    local dest="${WORK_DIR}/dl"
    rm -rf "$dest"

    local args=(collection download "$(build_spec "$name" "$version" "$type")" -p "$dest")
    source="${source:-${GALAXY_SERVER:-}}"
    [[ -n "$source" ]] && args+=(-s "$source")
    [[ -n "${GALAXY_EXTRA_ARGS:-}" ]] && args+=(${GALAXY_EXTRA_ARGS})

    if ! ansible-galaxy "${args[@]}" &>> "$LOG_FILE"; then
        log_status "KO" "$label"
        return 1
    fi

    local tarball files=()
    for tarball in "$dest"/*.tar.gz; do
        [[ -f "$tarball" ]] || continue
        files+=("$(basename "$tarball")")
        mv -f "$tarball" "$OUT_DIR/"
    done

    if [[ ${#files[@]} -eq 0 ]]; then
        log_status "KO" "${label} (nothing downloaded)"
    else
        log_status "OK" "${label} -> ${files[*]}"
    fi
}

# Same format as the requirements.yml ansible-galaxy itself writes next to
# downloaded tarballs, but covering everything present in OUT_DIR (several
# runs / several input files accumulate in the same directory). Only the
# newest version of each collection is listed, since installing two versions
# of the same collection conflicts; older tarballs stay in OUT_DIR and can
# be installed by hand.
write_requirements() {
    local file="${OUT_DIR}/requirements.yml" f base collection version
    declare -A newest=()
    while IFS= read -r f; do
        base="${f%.tar.gz}"
        collection="${base%-*}"
        newest[$collection]="$f"   # sort -V: last one wins = newest
    done < <(find "$OUT_DIR" -maxdepth 1 -type f -name '*.tar.gz' -printf '%f\n' | sort -V)

    {
        echo "collections:"
        for f in $(printf '%s\n' "${newest[@]}" | sort); do
            version="${f%.tar.gz}"
            version="${version##*-}"
            echo "- name: ${f}"
            echo "  version: ${version}"
        done
    } > "$file"
    echo "Requirements: ${file}"
}

write_report() {
    local report="${OUT_DIR}/report.txt" count=0
    {
        echo "Rapport de livraison — ansible"
        echo "Date : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "Collections présentes dans ${OUT_DIR} :"
        while IFS= read -r f; do
            echo "  ${f}"
            count=$((count + 1))
        done < <(find "$OUT_DIR" -maxdepth 1 -type f -name '*.tar.gz' -printf '%f\n' | sort -V)
    } > "$report"
    echo "Rapport : ${report} (${count} collection(s))"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Downloading Ansible collections from ${INPUT_FILE} to ${OUT_DIR}/"
    local name version source type
    while IFS=$'\x1f' read -r name version source type; do
        [[ -z "$name" ]] && continue
        download_collection "$name" "$version" "$source" "$type"
    done < <(list_collections)
    write_requirements
    write_report
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"
