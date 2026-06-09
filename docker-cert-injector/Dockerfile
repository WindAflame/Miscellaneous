ARG BASE_IMAGE=alpine:latest
FROM ${BASE_IMAGE}

ARG CERT_FILE=company-ca.crt

# Copie le certificat dans le conteneur
COPY ${CERT_FILE} /tmp/company-ca.crt

# Détection de l'OS et installation du certificat
RUN set -eux; \
    CERT_SRC=/tmp/company-ca.crt; \
    \
    if command -v apt-get > /dev/null 2>&1; then \
        # Debian / Ubuntu / python:slim
        apt-get update -qq && apt-get install -y --no-install-recommends ca-certificates; \
        cp "$CERT_SRC" /usr/local/share/ca-certificates/company-ca.crt; \
        update-ca-certificates; \
    \
    elif command -v apk > /dev/null 2>&1; then \
        # Alpine / python:alpine / sonar-scanner (Alpine-based)
        apk add --no-cache ca-certificates; \
        cp "$CERT_SRC" /usr/local/share/ca-certificates/company-ca.crt; \
        update-ca-certificates; \
    \
    elif command -v dnf > /dev/null 2>&1; then \
        # RHEL 8+ / UBI8 / Fedora
        dnf install -y ca-certificates; \
        cp "$CERT_SRC" /etc/pki/ca-trust/source/anchors/company-ca.crt; \
        update-ca-trust extract; \
    \
    elif command -v yum > /dev/null 2>&1; then \
        # CentOS 7 / RHEL 7
        yum install -y ca-certificates; \
        cp "$CERT_SRC" /etc/pki/ca-trust/source/anchors/company-ca.crt; \
        update-ca-trust extract; \
    \
    elif command -v zypper > /dev/null 2>&1; then \
        # openSUSE / SLES
        cp "$CERT_SRC" /etc/pki/trust/anchors/company-ca.crt; \
        update-ca-certificates; \
    \
    else \
        echo "ERROR: Unsupported OS — cannot install certificate" >&2; exit 1; \
    fi; \
    \
    rm -f "$CERT_SRC"
