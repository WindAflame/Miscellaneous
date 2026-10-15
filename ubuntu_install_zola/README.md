# ubuntu_install_zola

Installs or updates the [Zola](https://www.getzola.org/) static site generator on Ubuntu (x86_64 or aarch64) from the official GitHub release tarball.

## Usage

```bash
./main.sh                      # installs the default version (0.22.1)
./main.sh --version 0.23.6     # installs a specific version
ZOLA_VERSION=0.23.6 ./main.sh  # same, via the environment
./main.sh --help
```

The version can be overridden without editing the script, in order of priority:

1. `-v` / `--version <version>` option
2. `ZOLA_VERSION` from a `.env` file next to `main.sh`, or exported
3. Default version defined in the script

## Environment (.env or exported)

| Variable | Description | Default |
|----------|-------------|---------|
| `ZOLA_VERSION` | Zola version to install | `0.22.1` |
| `ARCH` | CPU arch (`x86_64` or `aarch64`) | `uname -m` |
| `INSTALL_DIR` | Installation directory | `/usr/local/bin` |

## Requirements

- Ubuntu x86_64 or aarch64
- `wget`, `tar`, `sudo`
