ARG BASE_IMAGE=alpine:latest
FROM ${BASE_IMAGE}

ARG CERT_FILE=company-ca.crt

COPY ${CERT_FILE} /tmp/${CERT_FILE}
COPY bases/ /tmp/cert-install/

RUN chmod +x /tmp/cert-install/*.sh \
    && sh /tmp/cert-install/install-cert.sh /tmp/${CERT_FILE} \
    && rm -rf /tmp/cert-install /tmp/${CERT_FILE}
