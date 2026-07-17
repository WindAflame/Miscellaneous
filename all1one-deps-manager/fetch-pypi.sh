#!/usr/bin/env bash
set -uo pipefail

# fetch-pypi.sh — Downloads Python packages from a requirements.txt or
# pyproject.toml into OUT_DIR and logs the status of each package.
#
# Usage: ./fetch-pypi.sh <requirements.txt|pyproject.toml> [out_dir]

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Friendly platform name -> manylinux glibc tag (approximate glibc version
# per distro). Pass a raw manylinux/musllinux tag in PLATFORMS to bypass
# this map entirely if you need exact accuracy.
declare -A PLATFORM_MAP=(
    [ubuntu20.04]="manylinux_2_31"
    [ubuntu22.04]="manylinux_2_35"
    [ubuntu24.04]="manylinux_2_39"
    [debian11]="manylinux_2_31"
    [debian12]="manylinux_2_36"
    [alma8]="manylinux_2_28"
    [alma9]="manylinux_2_34"
    [alma10]="manylinux_2_39"
    [rhel8]="manylinux_2_28"
    [rhel9]="manylinux_2_34"
    [rhel10]="manylinux_2_39"
)

load_env() {
    local env_file="${SCRIPT_DIR}/.env"
    [[ -f "$env_file" ]] && { set -a; source "$env_file"; set +a; }
}

usage() {
    cat <<EOF
Usage: $(basename "$0") <requirements.txt|pyproject.toml> [out_dir]

Downloads Python packages listed in a requirements.txt or pyproject.toml
into out_dir (default: out/pypi) and logs the status of each package
(OK|KO|SKIP), for every requested Python version x platform combination.

Environment (.env or exported):
  OUT_DIR          Output directory                  (default: out/pypi)
  LOG_FILE         Log file                           (default: \$OUT_DIR/pypi.log)
  PYTHON_VERSIONS  Target python-version(s), comma list and/or dotted
                   ranges, e.g. "3.9-3.14" or "311,312,313"  (optional,
                   default: current interpreter only)
  PLATFORMS        Target platform(s): comma list of friendly names
                   (ubuntu22.04, alma9, alma10, ...) or raw pip
                   --platform tags (manylinux_2_35_x86_64, ...) (optional,
                   default: current platform only)
  ARCH             CPU arch used with PLATFORMS friendly names
                   (default: x86_64)
  INDEX_URL        Custom pip index URL                (optional)
  PIP_EXTRA_ARGS   Extra args passed to "pip download"  (optional)

Known friendly platform names: ${!PLATFORM_MAP[@]}
EOF
}

check_args() {
    case "${1:-}" in
        -h|--help|"") usage; exit $([[ -z "${1:-}" ]] && echo 1 || echo 0) ;;
    esac
    INPUT_FILE="$1"
    if [[ ! -f "$INPUT_FILE" ]]; then
        echo "Error: file not found: $INPUT_FILE" >&2
        exit 1
    fi
    OUT_DIR="${2:-${OUT_DIR:-out/pypi}}"
    LOG_FILE="${LOG_FILE:-${OUT_DIR}/pypi.log}"
}

check_requirements() {
    command -v pip &>/dev/null || { echo "Error: pip is not installed" >&2; exit 1; }
}

setup() {
    mkdir -p "$OUT_DIR"
    : > "$LOG_FILE"

    if [[ -n "${PYTHON_VERSIONS:-}" ]]; then
        mapfile -t PY_VERSION_LIST < <(expand_python_versions "$PYTHON_VERSIONS")
    else
        PY_VERSION_LIST=("")
    fi

    if [[ -n "${PLATFORMS:-}" ]]; then
        mapfile -t PLATFORM_LIST < <(expand_platforms "$PLATFORMS")
    else
        PLATFORM_LIST=("")
    fi
}

# Expands "3.9-3.14" or "39,311,3.12" into pip --python-version tokens
# ("39" "310" "311" ... , no dot).
expand_python_versions() {
    local spec="$1" token start end i
    IFS=',' read -ra tokens <<< "$spec"
    for token in "${tokens[@]}"; do
        token="${token//[[:space:]]/}"
        [[ -z "$token" ]] && continue
        if [[ "$token" =~ ^3\.([0-9]+)-3\.([0-9]+)$ ]]; then
            start="${BASH_REMATCH[1]}"; end="${BASH_REMATCH[2]}"
            for (( i=start; i<=end; i++ )); do echo "3${i}"; done
        elif [[ "$token" =~ ^3\.([0-9]+)$ ]]; then
            echo "3${BASH_REMATCH[1]}"
        else
            echo "$token"
        fi
    done
}

# Expands a comma list of friendly platform names (or raw pip --platform
# tags, passed through as-is) into full "<tag>_<arch>" values.
expand_platforms() {
    local spec="$1" arch="${ARCH:-x86_64}" token base
    IFS=',' read -ra tokens <<< "$spec"
    for token in "${tokens[@]}"; do
        token="${token//[[:space:]]/}"
        [[ -z "$token" ]] && continue
        base="${PLATFORM_MAP[$token]:-}"
        if [[ -n "$base" ]]; then
            echo "${base}_${arch}"
        else
            echo "$token"
        fi
    done
}

log_status() {
    local status="$1" pkg="$2"
    printf '%-5s %s\n' "$status" "$pkg" | tee -a "$LOG_FILE"
}

# One requirement spec per non-comment, non-empty line.
extract_requirements_txt() {
    grep -vE '^[[:space:]]*(#|$)' "$INPUT_FILE"
}

# Reads project.dependencies from pyproject.toml. Uses tomllib (py3.11+)
# and falls back to a naive regex scan on older interpreters.
extract_pyproject_toml() {
    python3 - "$INPUT_FILE" <<'PY'
import re
import sys

path = sys.argv[1]
deps = []

try:
    import tomllib
    with open(path, "rb") as f:
        deps = tomllib.load(f).get("project", {}).get("dependencies", [])
except ModuleNotFoundError:
    text = open(path, encoding="utf-8").read()
    m = re.search(r"dependencies\s*=\s*\[(.*?)\]", text, re.S)
    if m:
        deps = [a or b for a, b in re.findall(r'"([^"]+)"|\'([^\']+)\'', m.group(1))]

for d in deps:
    print(d)
PY
}

list_packages() {
    if [[ "$INPUT_FILE" == *.toml ]]; then
        extract_pyproject_toml
    else
        extract_requirements_txt
    fi
}

package_name() {
    # Strips version/marker specifiers, keeps the bare distribution name.
    echo "$1" | sed -E 's/[<>=!~; ].*//' | tr 'A-Z_' 'a-z-'
}

already_downloaded() {
    local name
    name="$(package_name "$1")"
    compgen -G "${OUT_DIR}/${name}-*" > /dev/null 2>&1
}

try_download() {
    local spec="$1" version="$2" platform="$3"
    local args=(download "$spec" -d "$OUT_DIR" --no-input)
    [[ -n "$version" ]] && args+=(--python-version "$version")
    [[ -n "$platform" ]] && args+=(--platform "$platform" --only-binary=:all:)
    [[ -n "${INDEX_URL:-}" ]] && args+=(--index-url "$INDEX_URL")
    [[ -n "${PIP_EXTRA_ARGS:-}" ]] && args+=(${PIP_EXTRA_ARGS})

    pip "${args[@]}" &>> "$LOG_FILE"
}

download_package() {
    local spec="$1"

    if [[ ${#PY_VERSION_LIST[@]} -eq 1 && ${#PLATFORM_LIST[@]} -eq 1 ]] && already_downloaded "$spec"; then
        log_status "SKIP" "$spec"
        return 0
    fi

    local total=0 ok=0 version platform
    for version in "${PY_VERSION_LIST[@]}"; do
        for platform in "${PLATFORM_LIST[@]}"; do
            total=$((total + 1))
            try_download "$spec" "$version" "$platform" && ok=$((ok + 1))
        done
    done

    if [[ $ok -gt 0 ]]; then
        log_status "OK" "${spec} (${ok}/${total})"
    else
        log_status "KO" "${spec} (${ok}/${total})"
    fi
}

write_report() {
    local report="${OUT_DIR}/report.txt" count=0
    {
        echo "Rapport de livraison — pypi"
        echo "Date : $(date -u +%Y-%m-%dT%H:%M:%SZ)"
        echo
        echo "Paquets présents dans ${OUT_DIR} :"
        while IFS= read -r f; do
            echo "  ${f}"
            count=$((count + 1))
        done < <(find "$OUT_DIR" -maxdepth 1 -type f \( -name '*.whl' -o -name '*.tar.gz' -o -name '*.zip' \) -printf '%f\n' | sort)
    } > "$report"
    echo "Rapport : ${report} (${count} paquet(s))"
}

main() {
    load_env
    check_args "$@"
    check_requirements
    setup
    echo "Downloading Python packages from ${INPUT_FILE} to ${OUT_DIR}/"
    while IFS= read -r pkg; do
        [[ -z "$pkg" ]] && continue
        download_package "$pkg"
    done < <(list_packages)
    write_report
    echo "Done. Log: ${LOG_FILE}"
}

main "$@"
