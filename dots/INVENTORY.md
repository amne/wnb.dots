# Dotfiles inventory and decision log

This is the working checklist for deciding what to keep, remove, or change. **The approved implementation is complete; see section 12 for the implementation and verification record.**

## How to use this document

- Add a decision and any details after each `user comment:` prompt. Useful shorthand: `keep`, `remove`, `change: ...`, or `undecided`.
- Comments can apply to a whole group; individual tools are separated where their decisions are likely to differ.
- “Review note” describes what is currently present or a portability concern; it is not a decision.
- Original scope: 22 regular files, 12 hidden character-device entries, and one empty directory. At the follow-up after user comments, the hidden entries and `.claude/` were absent. There is no `.git` metadata in `/root/dots`.

## 1. Target profile (fill this in first)

- Which machines should the finished dotfiles support: Debian/Proxmox, other Linux, macOS, WSL, or a subset?
  - user comment: ideally it should work for any debian based linux + Mac. maybe too setup scripts would do it. let's forget WSL for now.
- Should installation work as root, as a regular user with sudo, or both? Should root and regular-user installations produce the same user environment?
  - user comment: both. some OSes, like proxmox, you use better/easier as root so it makes sense to have these work as root too. at least the actual dot files. any services should still aim for dedicated users
- Should Debian/apt be the only supported package manager, or should Homebrew remain optional?
  - user comment: on mac: brew. it's the best there. on linux: brew is last resort. now that I've learned it doesn't play well with rootful I'd avoid it if I can. I'd rather pull from git and compile than install from brew now
- Which shells must be configured: bash, zsh, or both?
  - user comment: bash only
- Should setup install everything automatically, or only link/copy configuration and print a manual package list?
  - user comment: it should be idempotent and install only shell config by default with some core packages like jq, yq (not the jq wrapper, the proper one), starship, latest neovim, fd, fzf, ripgrep
- Should existing destination files be preserved, backed up, or replaced? Should setup offer a dry run?
  - user comment: like I said, the setup should be idempotent. It should be able to check for conflicting changes and have --force flag that confirms "backup and replace" essentially
- Are Docker, Podman, Kubernetes, Terraform, PHP, cloud CLIs, and Rust development still wanted? Identify any required versions.
  - user comment: none are wanted anymore. I'll do the device specific setup after my configs are in place.

## 2. Setup orchestration

- `init/setup.sh` — main entry point; detects root/sudo, defines `have`, `ensure_line`, `apt_install`, and `copy_config`, then sources every active installer and shell fragment.
  - Review note: all active installers run unconditionally; there is no OS detection, dry run, or per-component selection. `apt_install` assumes dpkg/apt. Shell fragments are sourced into the setup process as well as referenced from rc files.
  - Review note: installer discovery uses dynamic `DOTS`, but rc lines hard-code `~/dots`; the final profile line also hard-codes `~/dots/10-profile`.
  - Review note: files under `init/opts/` and names beginning with `off-` are not run by this script.
  - user comment: here I think we should have setup-linux.sh and setup-mac.sh. Only one knows about apt, on mac it's brew all the way
- Root/sudo behavior in `init/setup.sh` — root uses an empty `SUDO`; non-root requires sudo.
  - Review note: system-wide changes and per-user changes are not separated, which matters for a rootful Proxmox install.
  - user comment: Sometimes my tmux could set SUDO it's either SUDO is missing or it's 0 (zero)
- `ensure_line` behavior — appends source lines to `~/.bashrc` and `~/.profile` without overwriting them.
  - user comment: keep
- `copy_config` behavior — skips any destination that already exists.
  - user comment: keep

## 3. Installers and packages

### Homebrew and core packages

- `init/scripts/10-install-brew.sh` — installs Homebrew through its remote installer when non-root; skips installation as root.
  - Review note: shell setup only recognizes `/home/linuxbrew/.linuxbrew/bin/brew`, the default Linuxbrew location; this is not a portable macOS/Linux path strategy.
  - user comment: let's split scripts into "mac" and "linux". on mac - keep, on linux - remove
- `20-bashrc-brew` — loads Linuxbrew shell environment and constructs `PKG_CONFIG_PATH`.
  - Review note: hard-coded Linuxbrew path; `PKG_CONFIG_PATH` is overwritten rather than appended; uses `find`, `grep`, and `sed` to discover pkgconfig directories.
  - user comment: see previous.
- `init/scripts/20-install-essentials.sh`: general build/runtime packages — `build-essential`, `procps`, `curl`, `file`, `git`, `zip`.
  - user comment: again, these are different on mac vs linux. on mac, build-essential doesn't exist. curl, git, zip are already installed I believe. let's remove for mac, keep for linux
- `init/scripts/20-install-essentials.sh`: PHP build dependencies — `autoconf`, `bison`, `m4`, `re2c`, `pkg-config`, `libsqlite3-dev`, `libxml2-dev`, `libssl-dev`, `libcurl4-openssl-dev`, `zlib1g-dev`, `libgd-dev`, `libonig-dev`, `libpqxx-dev`, `libreadline-dev`, `libzip-dev`.
  - Review note: comment says these are for PHP 8.2, while `init/opts/10-asdf-php.sh` installs PHP 8.3.
  - user comment: remove the php stuff
- `init/scripts/30-install-basics.sh`: Homebrew packages — `jq`, `yq`, `xq`, `ripgrep`, `difftastic`, `gpg2`.
  - user comment: keep, see mac/linux split comment above.
- `init/scripts/30-install-basics.sh`: non-Homebrew apt fallback — `jq`, `ripgrep`, `gnupg`.
  - Review note: fallback does not provide `yq`, `xq`, or `difftastic`, so behavior differs by host.
  - user comment: keep. see mac/linux split comment above
- `init/scripts/30-install-basics.sh`: `mycli` and `python3-paramiko` via apt.
  - user comment: remove
- Missing/undeclared package prerequisites — Terraform uses `wget` and `gpg`, but its installer does not ensure they are present; `bin/tmx` needs `fzf` and `tmux`, but the terminal-tools installer does not install them.
  - user comment: add fzf and gpg2 to basics.

### Version managers and runtimes

- `init/scripts/31-install-mise.sh` — installs mise using `curl https://mise.run | sh` unless already present.
  - user comment: remove
- `24-bashrc-mise` — activates `~/.local/bin/mise` for bash when present.
  - user comment: remove
- `21-bashrc-rust` — sources `~/.cargo/env` when present; no Rust installer is currently called.
  - user comment: remove
- `off-25-bashrc-asdf` — disabled asdf loader with active hard-coded source line `/home/amne/.asdf/asdf.sh`; older Homebrew asdf lines are commented out.
  - user comment: remove
- `init/opts/10-asdf-php.sh` — optional asdf PHP installer; adds PHP plugin, installs `8.3:latest`, and enables opcache, APCu, and Xdebug through PECL/config writes.
  - Review note: not called by `setup.sh`; uses a moving `latest` version and writes into the asdf installation.
  - user comment: remove

### Containers

- `init/scripts/40-install-podman.sh`: packages — `podman`, `podman-docker`, `uidmap`, `slirp4netns`, `passt`, `fuse-overlayfs`.
  - user comment: remove
- `init/scripts/40-install-podman.sh`: Docker CLI notice suppression — creates `/etc/containers/nodocker`.
  - user comment: remove
- `init/scripts/40-install-podman.sh`: Podman API socket — enables root socket with system systemctl, or user socket plus loginctl linger for non-root.
  - user comment: remove
- `init/scripts/40-install-podman.sh`: subordinate UID/GID handling — warns when `/etc/subuid` lacks an entry and prints a `usermod` remedy; does not apply it.
  - user comment: remove
- `init/scripts/off-40-install-docker.sh` — disabled Docker CE installer using Ubuntu's repository, a pinned Ubuntu 22.04 package version, direct `sudo`, service-file editing, and daemon config installation.
  - Review note: not called by `setup.sh`; Ubuntu-specific and not directly suitable for arbitrary Debian releases.
  - user comment: remove
- `etc/daemon.json` — legacy Docker daemon config exposing `tcp://127.0.0.1:2375`, `unix:///var/run/docker.sock`, and `fd://`, with iptables enabled.
  - Review note: only referenced by the disabled Docker installer; TCP port 2375 is unencrypted/unauthenticated by this config, although bound to localhost.
  - user comment: remove

### Kubernetes and cloud tooling

- `init/scripts/50-install-kubetools.sh`: `kubectl` — installs through snap channel `1.32/stable` if kubectl is absent.
  - Review note: silently skips when snap is unavailable; version/channel is pinned.
  - user comment: remove
- `init/scripts/50-install-kubetools.sh`: `krew` — Homebrew installation plus kubectl plugins `ctx` and `ns`.
  - user comment: remove
- `init/scripts/50-install-kubetools.sh`: `k9s` — installed only through Homebrew.
  - user comment: remove
- `init/scripts/50-install-kubetools.sh`: `minikube` — installed only through Homebrew.
  - user comment: remove
- `init/scripts/50-install-kubetools.sh`: `kubelogin` — installs `Azure/kubelogin/kubelogin` only through Homebrew.
  - user comment: remove
- `init/scripts/50-install-kubetools.sh`: `wslu` — installed on WSL for browser-link handling needed by kubelogin OIDC.
  - user comment: remove

### Terraform

- `init/scripts/60-install-terraform.sh` — adds HashiCorp's apt repository and installs Terraform `1.3.9`, falling back to the latest available version.
  - Review note: uses the host's `VERSION_CODENAME`; repository support must be checked for each Debian/Ubuntu target. Fallback can silently change the intended version.
  - user comment: remove

### Terminal tools

- `init/scripts/70-install-termtools.sh` — creates `~/bin` and `~/work`, copies Starship config, and installs `bin/tmx` if absent.
  - Review note: does not install Starship, tmux, or fzf; existing configs are never updated by setup.
  - user comment: keep

## 4. Shell startup and environment

General section comment: I'm always confused about what goes into .bash_profile/.profile and .bashrc
Use the best practice here to split where my env vars should go, where the aliases should sit where my prompt starship init should go, etc.

- `10-profile`: PATH entries — `~/bin`, `~/work/bin`, krew bin, `/usr/local/go/bin`, `~/go/bin`, and a versioned `~/work/lab/adr-tools/adr-tools-3.0.0/src` path.
  - user comment: see general comment above
- `10-profile`: commented minikube IP detection using `minikube`, `jq`, and a hard-coded profile name.
  - user comment: remove
- `10-profile`: pager/editor-related exports — `LESS=-SRXF`, `GPG_TTY=$(tty)`, and `GIT_EXTERNAL_DIFF=difft` (the latter appears twice).
  - user comment: keep LESS and GPG_TTY, remove GIT_EXTERNAL_DIFF
- `10-profile`: commented NVM initialization through `HOMEBREW_PREFIX`.
  - user comment: remove
- `10-profile`: `DEFAULT_IF` and `HOST_IP` detection using `ip route` and `ip -4 -o addr`.
  - Review note: Linux-specific; no macOS equivalent; used to derive `XDEBUG_IP`.
  - user comment: remove
- `10-profile`: `DOCKER_HOST` selection for rootful/rootless Podman sockets, with a commented legacy Docker TCP setting.
  - user comment: remove
- `10-profile`: `XDEBUG_IP="$HOST_IP"`.
  - user comment: remove
- `10-profile`: local OpenAI-compatible settings — `OPENAI_API_KEY="-"` and `OPENAI_API_HOST="http://127.0.0.1:8000"`.
  - Review note: the key is a placeholder, not a readable secret in this copy.
  - user comment: remove
- `10-profile`: `TABBY_DISABLE_USAGE_COLLECTION=1`.
  - user comment: remove
- `10-profile`: `FUZZYCD_MODE=i`.
  - user comment: keep
- `23-bashrc-starship` — initializes Starship for bash if the command exists.
  - user comment: keep but see general comment above for where to put it
- `30-bashrc-alias`: `wnbdots` — git alias using bare repo `$HOME/.wnbdots` and work tree `$HOME`.
  - user comment: keep
- `30-bashrc-alias`: `bumphelm` — runs `pybump bump --file Chart.yaml --level minor`.
  - user comment: remove
- `30-bashrc-alias`: `dockposer` — runs `composer:latest` in Docker, mounts the current directory at `/var/www/html`, and passes `--ignore-platform-reqs`.
  - Review note: assumes Docker/PHP Composer workflow; current-directory and argument quoting need review if retained.
  - user comment: remove

## 5. Standalone commands

- `bin/fix_wsl_binfmt.sh` — WSL/minikube workaround that writes to `/proc/sys/fs/binfmt_misc/WSLInterop` and `.../register`.
  - Review note: WSL-only, privileged, and not called by setup.
  - user comment: remove
- `bin/tmx` — selects a directory under `~/work` with `find`/`fzf` (or accepts one argument), then creates/switches tmux sessions.
  - Review note: depends on a particular directory layout; several variable expansions are unquoted.
  - user comment: keep

## 6. Starship configuration

- `etc/starship.toml`: prompt layout and core behavior — custom `format`, `line_break`, `cmd_duration`, `time`, `character`, `directory`, `memory_usage`, `status`, `sudo`, and `package`.
  - user comment: keep
- `etc/starship.toml`: Git display — `git_commit`, `git_status`, and `git_branch`, including custom counts, colors, and ahead/behind symbols.
  - user comment: keep
- `etc/starship.toml`: infrastructure/cloud display — `kubernetes`, `aws`, `azure`, `gcloud`, `docker_context`, `terraform`, and `pulumi`.
  - user comment: keep
- `etc/starship.toml`: language/tool modules — `buf`, `bun`, `c`, `cobol`, `conda`, `crystal`, `cmake`, `daml`, `dart`, `deno`, `dotnet`, `elixir`, `elm`, `fennel`, `gleam`, `golang`, `gradle`, `java`, `julia`, `kotlin`, `lua`, `nodejs`, `meson`, `nim`, `ocaml`, `perl`, `php`, `purescript`, `python`, `quarto`, `raku`, `ruby`, `rust`, `scala`, `solidity`, `swift`, `typst`, and `zig`.
  - Review note: most only customize symbols; unused modules can be removed as a bulk cleanup without changing installed tools.
  - user comment: keep
- `etc/starship.toml`: ecosystem/VCS modules — `fossil_branch`, `guix_shell`, `hg_branch`, `nix_shell`, `nats`, `opa`, `pijul_channel`, and `spack`.
  - user comment: keep
- `etc/starship.toml`: `[os.symbols]` — custom symbols for AIX, Alpaquita, AlmaLinux, Alpine, Amazon, Android, Arch, Artix, CachyOS, CentOS, Debian, DragonFly, Emscripten, EndeavourOS, Fedora, FreeBSD, Garuda, Gentoo, HardenedBSD, Illumos, Kali, Linux, Mabox, Macos, Manjaro, Mariner, MidnightBSD, Mint, NetBSD, NixOS, Nobara, OpenBSD, OpenCloudOS, openEuler, openSUSE, OracleLinux, Pop!_OS, Raspbian, Redhat, RedHatEnterprise, RockyLinux, Redox, Solus, SUSE, Ubuntu, Ultramarine, Unknown, Uos, Void, and Windows.
  - user comment: keep

## 7. Hidden entries follow-up

- Original hidden entries: `.bash_profile`, `.bashrc`, `.env`, `.gitconfig`, `.gitmodules`, `.idea`, `.mcp.json`, `.profile`, `.ripgreprc`, `.vscode`, `.zprofile`, `.zshrc`.
  - Initial review note: these were character special files with major/minor `1:3`, so their contents could not be inventoried.
  - Follow-up review note: after the sandbox was reportedly fixed, all 12 entries were **absent from `/root/dots`**, not present as readable files. Their contents therefore remain uninventoried. Restore them from the real source if they still need review.
  - user comment:
- `.claude/` — originally an empty directory; marked `remove` in the user comments and absent at follow-up.
  - user comment: remove

## 8. Cross-cutting cleanup decisions

- Hard-coded paths and user assumptions: `~/dots`, `/home/amne`, `/home/linuxbrew`, `~/work`, `/usr/local/go/bin`, and versioned adr-tools path.
  - user comment: make dynamic, auto-configurable, auto-discoverable
- Platform strategy: replace Ubuntu/WSL/Linuxbrew assumptions with explicit Debian, Linux, macOS, and WSL handling, or deliberately drop unsupported platforms.
  - user comment: yes, drop support for WSL though. debian approach should work with the new , reduced scope of these dotfiles
- Installation safety: remote `curl | sh`, apt repository changes, systemd changes, `/etc` writes, and rc-file modifications currently have different guardrails.
  - user comment: avoid `curl | sh` where possible
- Disabled legacy material (`off-*` files and commented configuration): remove entirely, retain as reference, or revive and modernize?
  - user comment: remove
- Secrets and local services: decide whether environment-specific values such as local API endpoints belong in shared dotfiles or a separate uncommitted local config.
  - user comment: most should be removed by now but it's ok to leave local api endpoints in shared dotfiles. I don't see how it can hurt
- Documentation/test strategy: should the revised repo include a README, supported-platform matrix, dry run, and syntax/smoke tests?
  - user comment: updated README is a must

## 9. Consolidated implementation brief

- Support Debian-based Linux and macOS; drop WSL. Use shared configuration logic with separate `setup-linux.sh` and `setup-mac.sh` entry points.
- Support root and regular-user installation on Linux. Install actual dotfiles for the invoking user; leave device-specific services to later, dedicated-user setup.
- Use apt on Linux and Homebrew on macOS. Remove Linuxbrew. Avoid `curl | sh` where possible; upstream source/build or release installation is preferred when apt does not provide the required package/version.
- Configure bash only. Put login/environment/PATH setup in login startup files and interactive aliases/prompt initialization in `.bashrc`; ensure login shells also load the interactive configuration where appropriate.
- Default setup should be idempotent and limited to shell configuration plus the agreed core packages. Detect conflicting destination changes; `--force` should confirm, back up, and replace them.
- Explicit core packages requested: `jq`, the proper Mike Farah `yq` (not a jq wrapper), Starship, latest Neovim, `fd`, `fzf`, and `ripgrep`.
- Remove mise, asdf/PHP, Rust setup, Docker/Podman, Kubernetes/cloud installers, Terraform, WSL helpers, mycli/paramiko, and their associated environment/aliases.
- Keep Starship and its current display configuration, `bin/tmx`, `wnbdots`, `LESS`, `GPG_TTY`, and `FUZZYCD_MODE`. Remove `GIT_EXTERNAL_DIFF` and the other marked environment settings.
- Make repository and user-specific paths dynamic/auto-discovered. Add an updated README and syntax/smoke tests.

## 10. Design points confirmed by the user

- **Hidden files:** should the 12 missing hidden entries be restored for inventory, or were they intentionally removed? In particular, existing `.gitconfig`, `.ripgreprc`, `.env`, and editor/MCP configs have not been reviewed.
answer: those were from bubblewrap
- **Exact default package set:** the core list names jq/yq/Starship/Neovim/fd/fzf/ripgrep, while later comments also say to keep `xq`, `difftastic`, and `gpg2`/`gnupg`, and explicitly add `gpg2`. Should all of those be installed by default? `bin/tmx` also requires `tmux`, which is not in the core list.
answer: merge my answers into one list of core packages. add tmux too, of course
- **Linux package sourcing:** Debian repositories may not provide the proper `yq`, latest Neovim, current Starship, `difftastic`, or `xq`. Confirm which may come from upstream releases/source and which should be dropped if unavailable. Also confirm supported CPU architectures (for example amd64 and arm64).
answer: look online for recommended installation paths that avoid brew for linux
- **macOS as root:** Homebrew refuses to run as root. Should macOS setup require a regular user, or accept a designated non-root user for Homebrew while installing user configs separately?
answer: macos by default is a regular user and most ubuntu installations are too. only proxmox I saw uses root. just focus on linux rootless and root and mac only rootless of course with sudo when needed
- **`SUDO` comment:** “Sometimes my tmux could set SUDO it's either SUDO is missing or it's 0 (zero)” is ambiguous. Should setup ignore inherited `SUDO` and derive privilege solely from the effective UID and sudo availability?
answer: yes, derive privilege from the most reliable source
- **Config replacement:** `copy_config` is marked `keep`, but the target profile requires conflict detection and `--force` backup/replace. Confirm that the helper's idempotent role should remain while its skip-only behavior is extended.
answer: confirm
- **`wnbdots`:** keep the alias, but should it continue to expect a separate bare repository at `~/.wnbdots`, or be rebound to the actual dotfiles repository location?
answer: continue with separate bare repo

## 11. Approved implementation (original proposal)

### Repository layout

- Replace the current numbered fragments and installer stack with:
  - `setup-linux.sh` and `setup-mac.sh` — explicit, visible entry points.
  - `init/lib/common.sh` — logging, flags, effective-UID privilege handling, and shared helpers.
  - `init/lib/config.sh` — idempotent rc lines, config installation, conflict detection, and backups.
  - `init/lib/packages-linux.sh` and `init/lib/packages-mac.sh` — OS-specific package installation.
  - `init/lib/upstream-linux.sh` and `init/tools-linux.conf` — architecture selection, pinned upstream versions, checksums, and per-user release installation.
  - `shell/profile.sh`, `shell/bashrc.sh`, and `shell/aliases.sh` — login environment, interactive behavior, and aliases respectively.
  - `etc/starship.toml` and `bin/tmx` — retained configuration/command, with `tmx` quoting and configurability fixes.
  - `tests/smoke.sh` and a new `README.md`.
- Remove the files marked `remove` above, including old `init/setup.sh`, Linuxbrew/mise/asdf files, container/Kubernetes/Terraform installers, WSL helper, and disabled Docker/PHP material.
- user comment: agree

### Bash startup flow

- Install managed fragments under `~/.config/dots/`; this avoids embedding the repository's current absolute path in shell files.
- For login startup, use an existing `~/.bash_profile`; if it is absent but `~/.profile` exists, use that instead; only create `~/.bash_profile` when neither exists. This avoids accidentally shadowing an existing `.profile`.
- Use `ensure_line` to add idempotent source lines without discarding existing user rc content. Login startup should source the managed profile and then `~/.bashrc`; `.bashrc` should source the managed interactive fragment only for interactive shells.
- `shell/profile.sh`: prepend `~/.local/bin` and `~/bin` to PATH when present; retain `LESS=-SRXF` and `FUZZYCD_MODE=i`. Drop krew/Go/adr-tools and other removed tool paths.
- `shell/bashrc.sh`: return early for non-interactive shells, initialize Starship when available, and source `aliases.sh`.
- `shell/aliases.sh`: retain only `wnbdots`, still using the separate bare repository at `~/.wnbdots` with work tree `~`.
- Set `GPG_TTY` only in interactive shells and only when `tty` succeeds, avoiding `not a tty` noise during scripts/SSH commands.
- Leave `.profile` and other unrelated existing content alone unless it is the selected login file. Document why bash reads `.bash_profile` instead of `.profile` when both exist.
- user comment: agree

### Merged core package manifest

- macOS/Homebrew: `jq`, `yq` (Mike Farah), `xq` (Sibprogrammer), `ripgrep`, `difftastic`, `gnupg`, `starship`, `neovim`, `fd`, `fzf`, and `tmux`.
  - Review note: current Homebrew has no `gpg2` formula; `gnupg` is the correct formula. Its `yq` and `xq` formulas are the intended distinct tools and both conflict with `python-yq`.
- Debian/apt baseline: retained general packages `build-essential`, `procps`, `curl`, `file`, `git`, and `zip`, plus `ca-certificates`, `jq`, `ripgrep`, `gnupg`, `fd-find`, `fzf`, and `tmux`.
  - Add the official per-user `fd` symlink to `fdfind` when needed, as recommended by fd's documentation.
- Debian/official upstream releases installed per-user: Mike Farah `yq`, Starship, latest stable Neovim, `difftastic`, and Sibprogrammer `xq`.
  - Do **not** install Debian's `yq` package: current Debian package metadata identifies it as kislyuk's Python/jq wrapper, not Mike Farah's Go implementation.
  - Use official versioned release archives/binaries under `~/.local/share/dots/tools/` with links in `~/.local/bin`; root uses `/root/.local/...`, while a regular user uses their own home. Apt packages remain system-wide.
  - Resolve latest stable Neovim on setup and skip reinstall when that version is already installed. Pin the other upstream tools in `tools-linux.conf` for repeatable runs rather than silently following moving `latest` URLs.
  - Initially target linux `amd64`/`x86_64` and `arm64`/`aarch64`, for which the inspected official projects publish assets. Fail clearly on unsupported architectures rather than selecting a wrong binary.
  - Verify published SHA-256 checksums where available (yq, xq, and Starship publish them); never pipe a remote installer into a shell.
- macOS must run as a regular user and refuses root before making changes. Linux derives privilege from effective UID, ignoring inherited `SUDO`; root needs no sudo, and non-root uses sudo only for apt/system-wide steps. Per-user files always belong to the invoking user.
- If Homebrew is absent on macOS, retain a macOS-only non-root bootstrap using a downloaded official installer file, not `curl | sh`.
- user comment: agree

### Official installation research used for this proposal

- [Mike Farah yq installation](https://github.com/mikefarah/yq#install) — official binaries for linux/darwin amd64 and arm64; the README says its old Debian package is unmaintained. [Debian's current yq package](https://packages.debian.org/stable/yq) is instead the Python wrapper from kislyuk/yq.
- [Neovim installation](https://github.com/neovim/neovim/blob/master/INSTALL.md#linux) — official latest-stable linux x86_64/arm64 archives and AppImages; Homebrew is supported on macOS.
- [Starship installation](https://github.com/starship/starship#installation) — apt on Debian 13+ and Ubuntu 25.04+, Cargo, or the official installer. Official versioned release archives also have `.sha256` assets, allowing a direct download without piping the installer to sh.
- [Difftastic installation](https://difftastic.wilfred.me.uk/installation.html) — official pre-built GitHub releases; no package in current Debian stable was found. Inspected linux releases provide x86_64 and aarch64 assets.
- [Sibprogrammer xq installation](https://github.com/sibprogrammer/xq#installation) — Homebrew on macOS, apt on newer Ubuntu/Debian, Go source, or release archives. [Debian's xq package](https://packages.debian.org/stable/xq) links to this same project. Inspected releases provide linux amd64/arm64 archives and `checksums.txt`.
- [fd installation](https://github.com/sharkdp/fd#on-debian) — Debian package is `fd-find`, executable is `fdfind`, and a per-user `fd` symlink is recommended.
- [fzf](https://github.com/junegunn/fzf#installation), [ripgrep](https://github.com/BurntSushi/ripgrep#installation), [jq](https://jqlang.github.io/jq/download/), [tmux](https://github.com/tmux/tmux/wiki/Installing), and [GnuPG](https://www.gnupg.org/download/index.html) all support their respective apt/Homebrew baseline routes.

### Safe, idempotent config behavior

- For each managed file: absent destination → install; identical content → skip; different content → preserve it, report a conflict, and finish with a clear nonzero status.
- `--force` means **back up and replace**: create a timestamped backup under `~/.local/share/dots/backups/`, print the backup path, then install the new file. Never overwrite an existing backup.
- Keep `ensure_line` for rc source lines and preserve unrelated existing content. Set executable mode only for `tmx` and setup/scripts.
- `bin/tmx` remains functional with `TMX_ROOT` defaulting to `~/work`, accepts an explicit directory, quotes expansions, and checks `tmux`/`fzf` dependencies with useful errors.
- user comment: agree

### Verification and documentation

- Run `bash -n` over every script/sourced shell fragment and smoke-test every installed command, including command identity for Mike Farah `yq` versus Python `yq`.
- Test login vs non-login and interactive vs non-interactive bash so PATH/environment/aliases/Starship land in the intended contexts without non-interactive noise.
- Test second-run idempotence, conflict preservation without `--force`, backup/replace with `--force`, root and non-root Linux, and regular-user macOS. Use disposable environments for destructive package/config tests.
- README must document supported systems/architectures, both entry points, all flags, package sources, startup-file order, backup location, upgrade behavior, `~/.wnbdots`, and `TMX_ROOT`.
- user comment:

## 12. Implementation and verification record

- **Status:** implemented according to the approved proposal. Added the Linux/macOS entry points, shared helpers, shell fragments, upstream Linux installer and manifest, isolated tests, smoke tests, and `README.md`; retained Starship and modernized `bin/tmx`; removed all legacy files marked `remove`.
- **Migration:** setup removes only exact legacy rc source lines, preserves unrelated content and symlinked rc files, and backs up modified rc files.
- **Isolated tests:** `tests/test.sh` passes, covering fresh installs, reruns, conflicts, forced backups, `.profile` selection, legacy and symlinked-rc migration, managed/conflicting links, checksum formats and mismatch rejection, raw/tar installation, updates, and bash startup contexts.
- **Real upstream test:** yq, Starship, latest stable Neovim, difftastic, and xq downloaded and ran successfully from their official Linux releases in a temporary home. Published yq/Starship/xq checksums verified successfully.
- **Full Linux entry point:** `setup-linux.sh` and `tests/smoke.sh` passed in a temporary home; a second run installed nothing. A separate unprivileged run verified sudo/apt behavior with inherited `SUDO=0` using mocked system package commands and real upstream downloads.
- **macOS:** root refusal before changes and a regular-user setup/Homebrew missing-package path passed using platform/Homebrew mocks. The macOS scripts pass `bash -n`, but have **not** been run on real macOS or with real Homebrew; run `./setup-mac.sh` and `./tests/smoke.sh` on a Mac for final platform validation.
- **Host safety:** validation used temporary homes/copies and mocked apt/sudo where applicable. No host packages were installed and no real user rc files were changed during testing.

## 13. Host tmux configuration discovered after implementation

- Source: `/root/.tmux.conf` on Debian 13 with tmux 3.5a. This updated file is **not currently in the repository**, and setup does not install or modify it.
- Shared candidates: mouse/status styling, current-directory splits, window/client key bindings, repeat-time, window styles, `xterm-keys`, `allow-rename`, and `detach-on-destroy`.
- External status integration: `status-right` runs `tailscale status --json` through `jq` every 15 seconds and falls back to `🔗 off`; Tailscale is installed on this host. This is optional and does not inherently prevent macOS use.
- Version-dependent settings: `extended-keys-format csi-u` requires tmux 3.5+, `extended-keys` is version/terminal-dependent, and `allow-passthrough` requires tmux 3.3+. Current Homebrew tmux is 3.8a, but an older macOS tmux will reject these directives.
- Terminal-dependent settings: `default-terminal="xterm-256color"`, the `Tc` override, Home/End sequences, and especially the custom OSC 52 `Ms=` clipboard override. The latter forces clipboard selection `c` and suppresses the application's original selection field; macOS clipboard behavior depends on Terminal.app/iTerm2/other terminal support.
- Proposed direction: import the updated config into shared `etc/tmux/common.conf` plus `linux.conf` and `mac.conf`, with setup installing the appropriate files through the existing conflict/backup mechanism. Keep version guards where useful instead of assuming every macOS tmux is current.
- user comment: Should I import this config into the repo using that shared/Linux/macOS split?
answer: yes
- user comment: Which macOS terminal and tmux version are you targeting, and should macOS clipboard integration use OSC 52, `pbcopy`/`pbpaste`, or both?
on mac iTerm2, but this should be somewhat terminal agnostic, no?
- user comment: Should Tailscale status, extended keys, and passthrough remain enabled on macOS, be version-guarded, or be Linux-only?
answer: enabled on both
- **Implementation:** added `etc/tmux/common.conf`, `linux.conf`, `mac.conf`, and `root.conf`. Setup installs shared and selected OS fragments under `~/.config/dots/tmux/` and a managed `~/.tmux.conf` loader. Tailscale is shared; extended keys and passthrough are enabled on both with version guards. Linux retains the custom OSC 52 override; macOS uses standard OSC 52 plus `pbcopy`/`pbpaste` fallback bindings for terminal independence.
- **Validation:** isolated tests cover Linux/macOS selection, conflicts, and backups. Both flavors parse successfully in isolated tmux 3.5a servers. Full Linux setup, isolated-server smoke tests, and second-run idempotence pass. Real iTerm2/macOS clipboard behavior still needs on-Mac validation.
- **Host impact:** the existing `/root/.tmux.conf` differs from the new loader, so the first real host run now needs `--force` once to back up and replace it. No host tmux file has been changed during implementation.
