# cert-inject

aa

## Alpine de base

docker build --build-arg BASE_IMAGE=alpine:3.20 -t my-alpine .

## Python sur Alpine

docker build --build-arg BASE_IMAGE=python:3.12-alpine -t my-python .

## SonarScanner

docker build --build-arg BASE_IMAGE=sonarsource/sonar-scanner-cli:7.2.0 -t my-sonar .

## Avec un certificat non standard

docker build --build-arg BASE_IMAGE=ubuntu:24.04 --build-arg CERT_FILE=mon-cert.crt -t my-ubuntu .
