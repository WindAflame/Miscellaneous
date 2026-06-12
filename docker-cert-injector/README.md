# docker-cert-injector

Injects an enterprise CA certificate into any Docker image, with automatic OS detection.

## How it works

The `Dockerfile` copies the `bases/` scripts into the image and runs `bases/install-cert.sh`.
That script detects the available package manager, delegates to the matching OS script, then
automatically runs `bases/python-tools.sh` if Python is present.

### OS-level scripts

| Script | Package manager | Distros |
| --- | --- | --- |
| `bases/apk.sh` | `apk` | Alpine, python:alpine, sonar-scanner |
| `bases/apt.sh` | `apt-get` | Debian, Ubuntu, python:slim |
| `bases/dnf.sh` | `dnf` | RHEL 8+, Fedora, UBI8 |
| `bases/yum.sh` | `yum` | CentOS 7, RHEL 7 |
| `bases/zypper.sh` | `zypper` | openSUSE, SLES |

### Python tools (optional — runs if Python is detected)

`bases/python-tools.sh` is called automatically after OS-level installation when `python3` or
`python` is found in the image. It covers:

| Tool | Mechanism |
| --- | --- |
| `twine`, `poetry`, any `requests`-based tool | cert appended to `certifi` bundle |
| `pip` / `pip3` | `pip config set global.cert` |
| `poetry` | `poetry config certificates.ca-bundle` |

## Setup

1. Copy `.env.template` to `.env` and fill in the values:

```bash
cp .env.template .env
```

```dotenv
BASE_IMAGE=python
BASE_IMAGE_TAG=3.12-alpine
CERT_FILE=company-ca.crt
```

`FULL_BASE_IMAGE` and `OUTPUT_TAG` are computed automatically from those values.

1. Place your certificate file at the root of the project:

```text
docker-cert-injector/
└── company-ca.crt   ← your certificate here
```

## Build

```bash
./scripts/build.sh
```

The script will:

- Generate `.env` from `.env.template` if it does not exist yet
- Validate that `BASE_IMAGE`, `BASE_IMAGE_TAG` and `CERT_FILE` are set
- Check that the certificate file is present
- Run `docker build` with the correct arguments

## Examples

### Alpine

```dotenv
BASE_IMAGE=alpine
BASE_IMAGE_TAG=3.20
CERT_FILE=company-ca.crt
```

### Python on Alpine

```dotenv
BASE_IMAGE=python
BASE_IMAGE_TAG=3.12-alpine
CERT_FILE=company-ca.crt
```

### SonarScanner

```dotenv
BASE_IMAGE=sonarsource/sonar-scanner-cli
BASE_IMAGE_TAG=7.2.0
CERT_FILE=company-ca.crt
```

The output image is tagged `${BASE_IMAGE}:${BASE_IMAGE_TAG}-modified` by default (configurable via `OUTPUT_TAG` in `.env`).

## Project structure

```text
docker-cert-injector/
├── .env.template          # variables template — commit this
├── .env                   # your local values — git-ignored
├── Dockerfile
├── bases/
│   ├── install-cert.sh    # entrypoint: detects OS, calls OS script then python-tools if needed
│   ├── apk.sh
│   ├── apt.sh
│   ├── dnf.sh
│   ├── yum.sh
│   ├── zypper.sh
│   └── python-tools.sh    # certifi + pip + poetry (auto-called if Python detected)
└── scripts/
    ├── env.sh             # generates .env from template if absent, then sources it
    └── build.sh           # validates env, runs docker build
```
