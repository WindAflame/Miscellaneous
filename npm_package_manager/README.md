# npm_package_manager

Scripts for downloading and publishing npm packages as tarballs.

## Scripts

### download_tarballs_from_npm.sh

Downloads all tarballs listed in a `package-lock.json` using `jq` + `curl` with parallel jobs.

```bash
./download_tarballs_from_npm.sh [LOCK] [OUT]
./download_tarballs_from_npm.sh --help
```

| Argument | Default | Description |
|----------|---------|-------------|
| `LOCK` | `package-lock.json` | Path to package-lock.json |
| `OUT` | `tarballs` | Output directory |

| Environment | Default | Description |
|-------------|---------|-------------|
| `PARALLEL` | `4` | Number of parallel downloads |
| `LOG_FILE` | `download.log` | Log file path |

**Requires:** `jq`, `curl`

---

### node-tgz-downloader.sh

Downloads tarballs via the `node-tgz-downloader` CLI (`download-tgz`).

```bash
./node-tgz-downloader.sh [LOCK] [OUT]
./node-tgz-downloader.sh --help
```

| Argument | Default | Description |
|----------|---------|-------------|
| `LOCK` | `package-lock.json` | Path to package-lock.json |
| `OUT` | `tarballs` | Output directory |

| Environment | Default | Description |
|-------------|---------|-------------|
| `LOG_FILE` | `download.log` | Log file path |

**Requires:** `npm install -g node-tgz-downloader`

---

### publish_npm_tarballs_to_registry.sh

Publishes `.tgz` tarballs to an npm-compatible registry.

```bash
./publish_npm_tarballs_to_registry.sh [PACKAGE_LOCATION] [REGISTRY]
./publish_npm_tarballs_to_registry.sh --help
```

| Argument | Default | Description |
|----------|---------|-------------|
| `PACKAGE_LOCATION` | `tarballs` | Directory containing `.tgz` files |
| `REGISTRY` | `https://registry.npmjs.org` | Target npm registry URL |

| Environment | Default | Description |
|-------------|---------|-------------|
| `LOG_FILE` | `publish.log` | Log file path |

**Requires:** `npm`, `curl`
