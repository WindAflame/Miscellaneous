# Miscellaneous Tools

A collection of utility scripts for various purposes.

## Git Bash Tools

Scripts to add missing tools to Git Bash on Windows.

### git4win_install_wget

Installs `wget` on Git Bash.

```bash
./git4win_install_wget/setup.sh      # Install
./git4win_install_wget/setup.sh -v   # Install (verbose)
./git4win_install_wget/setup.sh -u   # Uninstall
```

**Source:** [eternallybored.org](https://eternallybored.org/misc/wget/)

### git4win_install_makefile

Installs `make` on Git Bash.

```bash
./git4win_install_makefile/setup.sh      # Install
./git4win_install_makefile/setup.sh -v   # Install (verbose)
./git4win_install_makefile/setup.sh -u   # Uninstall
```

**Source:** [ezwinports](https://sourceforge.net/projects/ezwinports/files/)

### Common Features

All installation scripts share:

| Option | Description |
|--------|-------------|
| (none) | Silent installation |
| `-v` | Verbose mode (show details) |
| `-u` | Uninstall |

Each script performs:
- Requirements check (`check_requirements`)
- Install/uninstall (`setup`/`uninstall`)
- Status display (`status`)

## NPM Tools

### npm_tarballs

Scripts for downloading and publishing npm packages.

- `download_npm_tarballs.sh` - Download npm tarballs
- `publish_npm_to_registry.sh` - Publish to an npm registry
