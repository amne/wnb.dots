# Dotfiles

Idempotent bash configuration and core terminal tools for **Debian-based Linux** and **macOS**. WSL, Linuxbrew, Docker/Podman, Kubernetes, Terraform, PHP, mise, asdf, and Rust setup are intentionally outside this repository's scope.

## Supported systems

- Debian-based Linux using apt/dpkg, on `amd64`/`x86_64` or `arm64`/`aarch64`.
  - Run as root (for example, Proxmox) or as a regular user with sudo.
  - Apt packages are system-wide. Upstream tools and configuration are installed per-user.
- macOS on Intel or Apple Silicon, using Homebrew.
  - Run as a regular user. The script refuses root because Homebrew does.
- Bash only. Other shells are not configured.

## Install

```bash
./setup-linux.sh       # Debian-based Linux
./setup-mac.sh         # macOS
```

Both entry points install shell configuration and the core packages. They are safe to rerun: identical files and installed package versions are skipped.

```bash
./setup-linux.sh --force
./setup-mac.sh --force
```

`--force` means **back up and replace** for conflicting managed files and links. Without it, conflicting files are preserved, reported, and cause a nonzero exit. Backups are stored under:

```text
~/.local/share/dots/backups/<timestamp>-<pid>-<number>/
```

The original absolute destination path is reproduced below that directory. Existing backups are never overwritten.

Use `-h` or `--help` for command-line help.

## Packages

### Linux

Apt installs only missing packages:

- General: `build-essential`, `procps`, `curl`, `file`, `git`, `zip`, `ca-certificates`
- Tools: `jq`, `ripgrep`, `gnupg`, `fd-find`, `fzf`, `tmux`

Official per-user releases install:

- Mike Farah `yq` — **not** Debian's Python/jq-wrapper `yq` package
- Starship
- Latest stable Neovim
- Difftastic (`difft`)
- Sibprogrammer `xq`

These tools live in `~/.local/share/dots/tools/<tool>/<version>/` and are linked into `~/.local/bin`. Previous versions are retained. yq, Starship, and xq downloads are checked against their published SHA-256 data. Neovim and difftastic use versioned HTTPS release assets because the inspected releases did not publish checksum files for those assets.

Pinned versions are in [`init/tools-linux.conf`](init/tools-linux.conf). Neovim alone resolves `latest-stable` on each setup run. Managed tool links update automatically; unexpected files at link destinations still require `--force`.

Debian's `fd-find` package names its executable `fdfind`; setup adds `~/.local/bin/fd` as the recommended per-user link.

### macOS

Homebrew installs only missing formulae:

```text
jq yq xq ripgrep difftastic gnupg starship neovim fd fzf tmux
```

Here `yq` is Mike Farah's implementation and `xq` is Sibprogrammer's XML/HTML tool. `gnupg` supplies GnuPG; there is no separate `gpg2` formula. If `python-yq` is installed, setup stops with instructions because it conflicts with the requested tools.

If Homebrew is absent, setup downloads the official installer to a temporary file and runs it as the regular user. It may request sudo. Remote installers are never piped directly into a shell.

## Bash startup order

Managed fragments are installed in `~/.config/dots/`:

- `profile.sh`: PATH, `LESS=-SRXF`, and `FUZZYCD_MODE=i`
- `bashrc.sh`: interactive-only Starship initialization, aliases, and `GPG_TTY` when a TTY exists
- `aliases.sh`: the retained `wnbdots` alias

For login shells, setup uses the first applicable file:

1. Existing `~/.bash_profile`
2. Existing `~/.profile` when `.bash_profile` is absent
3. A new `~/.bash_profile` when neither exists

This prevents a new `.bash_profile` from accidentally shadowing an existing `.profile`. Bash reads `.bash_profile` instead of `.profile` when both exist.

The selected login file sources `profile.sh` first. If it does not already source `~/.bashrc`, setup adds an interactive-only source line; an existing bashrc source is reused rather than duplicated. `~/.bashrc` sources the managed interactive fragment, which returns immediately for non-interactive shells. Existing unrelated rc content is preserved and source lines are added only once.

When upgrading from the old numbered fragments, setup removes only the exact known legacy source lines from the selected login file and `~/.bashrc`. It backs up each modified rc file first.

## `wnbdots`

The alias retains the separate bare-repository workflow:

```bash
wnbdots status
wnbdots add .bashrc
```

Setup does **not** create `~/.wnbdots`; create and populate that separate bare repository independently if you use this alias.

## tmux configuration

Setup installs a small `~/.tmux.conf` loader which sources:

- `~/.config/dots/tmux/common.conf` — shared styling, Tailscale status, keybindings, and version-guarded extended keys/passthrough.
- `~/.config/dots/tmux/os.conf` — the Linux or macOS fragment selected by the setup entry point.

The shared config requires tmux 3.2+ for numeric version guards. Extended-key formatting is enabled on tmux 3.5+, and passthrough on tmux 3.3+; Tailscale status, extended keys, and passthrough are intended for both platforms when supported.

Linux retains the host's custom OSC 52 `Ms=` override for Pi clipboard behavior. macOS keeps standard OSC 52 (supported by iTerm2) without that override and adds native fallbacks: `y` in copy-mode copies through `pbcopy`, and prefix then `C-y` pastes through `pbpaste`. Thus application clipboard integration and explicit copy/paste do not depend solely on one terminal's custom override.

Importing the updated host config changes `~/.tmux.conf` into the managed loader. The first run will report that existing file as a conflict; use `--force` once to back it up and replace it. Subsequent runs are idempotent. Setup does not reload running tmux servers; reload manually with:

```bash
tmux source-file "$HOME/.tmux.conf"
```

## `tmx`

`tmx` is installed as `~/.local/bin/tmx` and requires `tmux`; interactive project selection also requires `fzf`.

```bash
tmx                         # choose under ~/work with fzf
tmx ~/work/project          # explicit project directory
TMX_ROOT=~/src tmx          # choose under a different root
```

It creates or switches to a tmux session named after the project directory. Inside tmux it switches clients; outside tmux it starts or attaches a session.

## Tests

Run isolated regression tests (no root, apt, network, or real-home changes):

```bash
./tests/test.sh
```

After installing on a machine, run command and syntax smoke tests:

```bash
./tests/smoke.sh
```

The smoke test also verifies that `yq` identifies itself as Mike Farah's implementation and that Starship can initialize bash.

## Scope and device-specific setup

This repository intentionally does not configure services or device-specific development stacks. Install Docker/Podman, Kubernetes, cloud CLIs, Terraform, PHP, Rust, and similar tools separately after the base configuration is in place, using dedicated service users where appropriate.

`INVENTORY.md` retains the original inventory, decisions, installation research, and approved design for reference.
