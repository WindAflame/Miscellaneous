#!/usr/bin/env bash

PACKAGE_LOCATION=${1:-$(pwd)/tarballs}
REGISTRY=${2:-https://registry.npmjs.org}
LOG_FILE="publish.log"
PACKAGES_FILE="packages_published.txt"

# Counters
PUBLISHED_COUNT=0
SKIPPED_COUNT=0
ERROR_COUNT=0

check_requirements() {
    # Check if npm is installed
    if ! command -v npm &> /dev/null; then
        echo "Error: npm is not installed"
        echo "Please install Node.js and npm from https://nodejs.org/"
        exit 1
    fi

    # Check if directory exists and is readable
    if [ ! -d "$PACKAGE_LOCATION" ]; then
        echo "Error: Directory '$PACKAGE_LOCATION' does not exist"
        echo "Please create the directory or provide a valid path as first argument"
        echo "Usage: $0 [path_to_tarballs_directory]"
        exit 1
    fi

    if [ ! -r "$PACKAGE_LOCATION" ]; then
        echo "Error: Cannot read directory '$PACKAGE_LOCATION'"
        echo "Please check your permissions"
        exit 1
    fi

    # Check if logged to registry
    if ! npm whoami --registry="$REGISTRY" &> /dev/null; then
        echo "Error: Not logged in to registry $REGISTRY"
        echo "Please login using: npm login --registry=$REGISTRY"
        exit 1
    fi

    echo "All requirements met. Registry: $REGISTRY"
    echo "Package location: $PACKAGE_LOCATION"
    echo ""
}

publish_packages() {
    # Initialize log files
    > "$LOG_FILE"
    > "$PACKAGES_FILE"

    echo "Starting package publication..."
    echo "======================================"

    local package_count=$(find "$PACKAGE_LOCATION" -regex ".*\.tgz" | wc -l)
    echo "Found $package_count package(s) to process"
    echo ""

    for package in $(find "$PACKAGE_LOCATION" -regex ".*\.tgz"); do
        local package_basename=$(basename "$package")

        # Extract package name from path: between node_modules/ and .tgz file
        # Example: /path/node_modules/@scope/package/file.tgz -> @scope/package
        local pkg_name=$(echo "$package" | sed -n 's|.*/node_modules/\(.*\)/[^/]*\.tgz|\1|p')

        # Extract version from filename (format: package-version.tgz or similar)
        local pkg_version=$(basename "$package" .tgz | grep -oE '[0-9]+\.[0-9]+\.[0-9]+(-[a-zA-Z0-9.]+)?$')

        if [ -z "$pkg_name" ]; then
            echo "WARNING: Could not extract package name from path: $package_basename" >> "$LOG_FILE"
            ((ERROR_COUNT++))
            continue
        fi

        if [ -z "$pkg_version" ]; then
            echo "WARNING: Could not extract version from filename: $pkg_name" >> "$LOG_FILE"
            ((ERROR_COUNT++))
            continue
        fi

        # Check if package already exists on registry
        if npm view "$pkg_name@$pkg_version" --registry="$REGISTRY" &> /dev/null; then
            echo "SKIPPED: $pkg_name@$pkg_version (already exists)" >> "$LOG_FILE"
            ((SKIPPED_COUNT++))
        else
            # Publish package
            if npm publish "$package" --registry="$REGISTRY" >> "$LOG_FILE" 2>&1; then
                echo "SUCCESS: Published $pkg_name@$pkg_version" >> "$LOG_FILE"
                echo "$pkg_name = $pkg_version" >> "$PACKAGES_FILE"
                ((PUBLISHED_COUNT++))
            else
                echo "ERROR: Failed to publish $pkg_name@$pkg_version" >> "$LOG_FILE"
                echo "✗ Failed to publish $pkg_name@$pkg_version"
                ((ERROR_COUNT++))
            fi
        fi
    done

    echo "Publication process completed"
}

generate_summary() {
    echo ""
    echo "======================================"
    echo "Summary:"
    echo "  - Published: $PUBLISHED_COUNT"
    echo "  - Skipped: $SKIPPED_COUNT"
    if [ $ERROR_COUNT -gt 0 ]; then
        echo "  - Errors: $ERROR_COUNT"
    fi
    echo "  - Detailed logs: $LOG_FILE"
    echo "  - Published packages list: $PACKAGES_FILE"
    echo "======================================"
}

# Main
check_requirements
publish_packages
generate_summary