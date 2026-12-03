# all1one-deps-manager

Scripts to fetch dependencies (Docker images, Go modules, npm/PyPI packages,
VS Code extensions, Packer plugins, Ansible collections) on an internet-connected machine, transfer them into an
airgapped environment, and publish the ones that have an internal registry
equivalent (Go, npm, PyPI) there.

## Context: updating packages in an airgapped environment

An airgapped environment has no internet access: you can't run `npm install`,
`pip install`, `go mod download`, or `docker pull` directly on it. The
workflow is therefore split in a few steps:

1. **On a connected machine**, generate/update the file that describes the
   wanted dependencies (see table below), then run the matching
   `fetch-*.sh` script: it downloads everything into `out/<lang>/`.
2. **Transfer** the content of `out/<lang>/` (USB drive, network vault,
   etc.) to the airgapped environment, then install the packages from these
   local files there (no repull/redownload needed).
3. **Optionally**, if the airgapped environment (or a relay machine with
   access to it) hosts an internal registry, run the matching
   `publish-*.sh` script to push the fetched artifacts into it, so other
   machines on the airgapped network can consume them like any normal
   registry. This step only exists for Go, npm and PyPI — Docker images and
   VS Code extensions are loaded/installed directly from their saved
   files, there's no intermediate registry step for them here.

| Script | Source of truth | Update command (connected machine) |
|---|---|---|
| `fetch-npm.sh` | `package-lock.json` | `npm install` / `npm update` |
| `fetch-pypi.sh` | `requirements.txt` or `pyproject.toml` | edit the file, or `pip-compile` |
| `fetch-go.sh` | `go.mod` / `go.sum` | `go get -u ./...` then `go mod tidy` |
| `fetch-docker.sh` | `images.txt` (free-form list) | edit the file |
| `fetch-vscode.sh` | `extensions.txt` (free-form list) | edit the file |
| `fetch-packer.sh` | `plugins.txt` (free-form list) or a `*.pkr.hcl` template | edit the file |
| `fetch-ansible.sh` | `requirements.yml` or `collections.txt` (free-form list) | edit the file |

**Important for npm/PyPI/Go**: these three ecosystems already have a
lockfile resolved upstream by their native tooling. These scripts are simple
mirrors of that lockfile — to get newer versions, update the lockfile with
the native tool (`npm update`, `go get -u`, ...) on the connected machine,
then rerun the fetch script. They don't have a built-in "grab the latest
version" option.

`fetch-docker.sh`, `fetch-vscode.sh`, `fetch-packer.sh` and
`fetch-ansible.sh` don't have that intermediate lockfile (neither Packer
nor ansible-galaxy produce one: their input is a hand-written list, or the
native file holding version constraints): that's why only these offer an
option to go fetch a newer version directly (`--force-update`). In their
lists, a pinned version acts as the lock; a missing version means "latest".

| Script | Pushes into | Reads from |
|---|---|---|
| `publish-go.sh` | a Go hosted registry | the `go-modules-*.tar.gz` archive produced by `fetch-go.sh` |
| `publish-npm.sh` | any npm-compatible registry | the `.tgz` tarballs produced by `fetch-npm.sh` |
| `publish-pypi.sh` | a PyPI hosted registry | the wheels/sdists produced by `fetch-pypi.sh` |

## Common configuration

Each script reads an optional `.env` file next to it (copy `.env.example`
to `.env` and adjust). Any variable can also be overridden via a CLI
argument or an exported environment variable. Default output and logs:
`out/<lang>/` and `out/<lang>/<lang>.log`. Each script also writes
`out/<lang>/report.txt` summarizing what was delivered, plus a per-item
status (`OK`/`KO`/`SKIP`) in the log.

## Usage per script

### npm — `fetch-npm.sh <package-lock.json> [out_dir] [--deep]`

```bash
./fetch-npm.sh path/to/package-lock.json
./fetch-npm.sh path/to/package-lock.json --deep   # deep fetch
```

Downloads every tarball resolved in the lockfile. `PARALLEL` (default 4)
controls the number of concurrent downloads.

With `--deep`, the download is delegated to
[node-tgz-downloader](https://github.com/Meir017/node-tgz-downloader) (the
`download-tgz` CLI) instead of the built-in jq/curl extraction — useful for
a more thorough pull, with built-in retries and tarball validation. If
`download-tgz` isn't installed, the script offers to install it (`npm
install -g node-tgz-downloader`). Its output is reformatted into the same
`OK`/`KO`/`SKIP` log convention as the rest of this repo.

### PyPI — `fetch-pypi.sh <requirements.txt|pyproject.toml> [out_dir]`

```bash
PYTHON_VERSIONS=3.11,3.12 PLATFORMS=ubuntu22.04,alma9 ./fetch-pypi.sh requirements.txt
```

Downloads packages for one or more target Python versions and platforms
(useful to deliver everything an airgapped server with a different
OS/interpreter will need in one go).

### Go — `fetch-go.sh <go.mod> [out_dir]`

```bash
./fetch-go.sh path/to/go.mod
```

Downloads every module (direct + transitive) resolved in `go.mod`/`go.sum`
and produces a `.tar.gz` + `.sha256` archive in `out/go/`.

### Docker — `fetch-docker.sh <images.txt> [out_dir] [--force-update]`

```bash
./fetch-docker.sh images.txt
./fetch-docker.sh images.txt --force-update   # refresh even already-saved tars
```

`images.txt`: one image per line (`nginx:1.27`, `ghcr.io/org/app:tag`, ...).
By default an already-saved image is skipped; `--force-update` (or
`FORCE_UPDATE=true`) always re-pulls and re-saves it — useful if the tag
points to a mutable image (`latest`, ...) that moved since the last run. The
tag stays exactly what's written in `images.txt`.

### VS Code — `fetch-vscode.sh <extensions.txt> [out_dir] [--force-update] [--vscode-version <x.y.z>]`

```bash
./fetch-vscode.sh extensions.txt
./fetch-vscode.sh extensions.txt --force-update
./fetch-vscode.sh extensions.txt --vscode-version 1.85.0
```

`extensions.txt`: one extension per line, either `publisher.name` (resolved
to the latest version) or `publisher.name@x.y.z` (pinned, downloaded as-is
unless `--force-update`). `--vscode-version` restricts resolution to
versions compatible with the target airgapped environment's VS Code
version.

### Packer — `fetch-packer.sh <plugins.txt|template.pkr.hcl> [out_dir] [--force-update]`

```bash
./fetch-packer.sh plugins.txt
./fetch-packer.sh build.pkr.hcl                  # resolves required_plugins
./fetch-packer.sh plugins.txt --force-update     # ignore pins, take latest
```

Packer has no lockfile, so two inputs are accepted:

- `plugins.txt`: one plugin per line, `<source> [version]` (also
  `<source>@v<version>`), e.g. `github.com/hashicorp/amazon 1.8.4`. Without
  a version, the newest release is installed. Each line goes through
  `packer plugins install`.
- a `*.pkr.hcl` template: its `required_plugins` constraints are resolved by
  `packer init` (`-upgrade` with `--force-update`).

Plugins are installed into `out/packer/plugins/`, which has the exact
layout of Packer's plugin directory (binary + `_SHA256SUM`). On the
airgapped side, copy it to `~/.config/packer/plugins/` or point
`PACKER_PLUGIN_PATH` at it. Requires `packer` on the connected machine;
plugins are fetched for **that machine's OS/arch** (Packer limitation), so
run it on the same platform as the target. Set `GITHUB_TOKEN` if you hit
the GitHub API rate limit.

### Ansible — `fetch-ansible.sh <requirements.yml|collections.txt> [out_dir] [--force-update]`

```bash
./fetch-ansible.sh requirements.yml
./fetch-ansible.sh collections.txt --force-update
```

- `requirements.yml` (preferred, native format): the `collections:` list
  (plain names or `name`/`version`/`source`/`type` entries). Roles are
  ignored: `ansible-galaxy` has no download command for them.
- `collections.txt`: one collection per line, `<namespace.name> [version]`
  where version can be `1.2.3`, `==1.2.3` or a range like `:>=1.5.0`.

Each collection is downloaded with its dependencies via `ansible-galaxy
collection download` (`GALAXY_SERVER` to use another Galaxy / Automation
Hub, `GALAXY_EXTRA_ARGS` for e.g. `--no-deps`). An exact version already
present is skipped. The script then writes `out/ansible/requirements.yml`
listing the tarballs (newest version per collection), so on the airgapped
side:

```bash
cd out/ansible && ansible-galaxy collection install -r requirements.yml
```

## Publishing to an internal registry (airgapped side)

Once the fetched artifacts are transferred into the airgapped environment,
these scripts push them into an internal registry so other machines on
that network can install/download from it normally.

### Go — `publish-go.sh <archive_dir>`

```bash
REGISTRY_USER=deploy REGISTRY_PASS=xxx REGISTRY_URL=https://registry.internal ./publish-go.sh /path/to/out/go
```

Extracts the most recent `go-modules-*.tar.gz` found in `archive_dir`
(verified against its `.sha256` if present) and uploads every module
version it contains to a Go hosted registry repository (`REGISTRY_REPO`,
default `go-hosted`), skipping versions already present. Requires a
registry that supports direct zip upload of the go hosted format.

### npm — `publish-npm.sh [package_location] [registry]`

```bash
npm login --registry=https://registry.internal
./publish-npm.sh out/npm https://registry.internal
```

Runs `npm publish` for every `.tgz` in `package_location` (default:
`tarballs`) against `registry` (default: `https://registry.npmjs.org`).
Requires being already logged in to that registry (`npm login`). Packages
already published (`E409`/`EPUBLISHCONFLICT`) are reported but not treated
as a hard failure.

### PyPI — `publish-pypi.sh -u <registry_url> [-p <packages_path>] [-c <cert>]`

```bash
./publish-pypi.sh -u https://registry.internal -p out/pypi
```

Uploads every wheel/sdist in `packages_path` (default: `/mnt/shared/apps/pypi`)
to a PyPI hosted registry via `twine`, skipping files already present, then
updates a local `pypi_packages_version.txt` release-notes file next to the
script. Prompts for `TWINE_USERNAME`/`TWINE_PASSWORD` if not already
exported. `-c` points to the registry's TLS certificate (default:
`registry.cert` next to the script). Existing-file detection uses a
Nexus-style asset-search REST endpoint, so a Nexus-compatible registry is
required for that part.
