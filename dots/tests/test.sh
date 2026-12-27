#!/usr/bin/env bash
set -Eeuo pipefail

DOTS_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/common.sh"
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/config.sh"
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/upstream-linux.sh"

TEST_ROOT=$(mktemp -d "${TMPDIR:-/tmp}/dots-tests.XXXXXX")
trap 'rm -rf "$TEST_ROOT"' EXIT
CASE_HOME=""

fail() {
    printf 'not ok - %s\n' "$*" >&2
    exit 1
}

assert_contains() {
    grep -qF -- "$2" "$1" || fail "$1 does not contain: $2"
}

assert_not_contains() {
    if grep -qF -- "$2" "$1"; then
        fail "$1 unexpectedly contains: $2"
    fi
}

reset_case() {
    CASE_HOME="$TEST_ROOT/$1"
    HOME="$CASE_HOME"
    DOTS_HOME="$HOME"
    DOTS_DATA_HOME="$HOME/.local/share/dots"
    DOTS_BIN_HOME="$HOME/.local/bin"
    DOTS_BACKUP_ROOT="$HOME/backups"
    TMUX_FLAVOR=linux
    FORCE=0
    CONFIG_CONFLICTS=0
    BACKUP_COUNT=0
    LAST_BACKUP=""
    mkdir -p "$HOME"
}

# Fresh installation, idempotence, conflict preservation, and forced backup.
reset_case fresh
install_shell_config
assert_no_conflicts
configure_shell_startup
[[ -f "$HOME/.bash_profile" ]] || fail "fresh login file was not created"
cmp -s "$DOTS_ROOT/shell/profile.sh" "$HOME/.config/dots/profile.sh" || fail "profile differs"
cmp -s "$DOTS_ROOT/etc/starship.toml" "$HOME/.config/starship.toml" || fail "starship differs"
cmp -s "$DOTS_ROOT/etc/tmux/common.conf" "$HOME/.config/dots/tmux/common.conf" || fail "tmux common config differs"
cmp -s "$DOTS_ROOT/etc/tmux/linux.conf" "$HOME/.config/dots/tmux/os.conf" || fail "Linux tmux config differs"
cmp -s "$DOTS_ROOT/etc/tmux/root.conf" "$HOME/.tmux.conf" || fail "tmux loader differs"
[[ -x "$HOME/.local/bin/tmx" ]] || fail "tmx is not executable"
install_shell_config
configure_shell_startup
assert_no_conflicts
[[ $(grep -cF '. "$HOME/.config/dots/bashrc.sh"' "$HOME/.bashrc") -eq 1 ]] || fail "rc line duplicated"
printf '# local change\n' >> "$HOME/.config/starship.toml"
install_shell_config
(( CONFIG_CONFLICTS == 1 )) || fail "conflict was not recorded"
assert_contains "$HOME/.config/starship.toml" '# local change'
CONFIG_CONFLICTS=0
FORCE=1
install_shell_config
cmp -s "$DOTS_ROOT/etc/starship.toml" "$HOME/.config/starship.toml" || fail "force did not replace config"
backup=$(find "$DOTS_BACKUP_ROOT" -type f -name starship.toml -print -quit)
[[ -n "$backup" ]] || fail "forced replacement did not create a backup"
assert_contains "$backup" '# local change'
printf 'ok - fresh/idempotent/conflict/force config handling\n'

# macOS flavor selection and one-time replacement of an existing host config.
reset_case tmux-mac
TMUX_FLAVOR=mac
install_shell_config
assert_no_conflicts
cmp -s "$DOTS_ROOT/etc/tmux/mac.conf" "$HOME/.config/dots/tmux/os.conf" || fail "macOS tmux config was not selected"
printf '# host tmux changes\n' >> "$HOME/.tmux.conf"
install_shell_config
(( CONFIG_CONFLICTS == 1 )) || fail "host tmux conflict was not recorded"
assert_contains "$HOME/.tmux.conf" '# host tmux changes'
CONFIG_CONFLICTS=0
FORCE=1
install_shell_config
cmp -s "$DOTS_ROOT/etc/tmux/root.conf" "$HOME/.tmux.conf" || fail "force did not install tmux loader"
tmux_backup=$(find "$DOTS_BACKUP_ROOT" -type f -name .tmux.conf -print -quit)
[[ -n "$tmux_backup" ]] || fail "tmux replacement did not create a backup"
assert_contains "$tmux_backup" '# host tmux changes'
printf 'ok - macOS tmux selection and host config backup\n'

# Existing .profile must not be shadowed, and only exact legacy lines are removed.
reset_case migration
printf '# keep profile\n. ~/dots/10-profile\n' > "$HOME/.profile"
printf '# keep bashrc\n. ~/dots/20-bashrc-brew\n. ~/dots/30-bashrc-alias\n' > "$HOME/.bashrc"
install_shell_config
assert_no_conflicts
configure_shell_startup
[[ ! -e "$HOME/.bash_profile" ]] || fail ".bash_profile shadowed existing .profile"
assert_contains "$HOME/.profile" '# keep profile'
assert_contains "$HOME/.profile" '. "$HOME/.config/dots/profile.sh"'
assert_not_contains "$HOME/.profile" '. ~/dots/10-profile'
assert_contains "$HOME/.bashrc" '# keep bashrc'
assert_not_contains "$HOME/.bashrc" '. ~/dots/20-bashrc-brew'
assert_not_contains "$HOME/.bashrc" '. ~/dots/30-bashrc-alias'
[[ -n $(find "$DOTS_BACKUP_ROOT" -type f -name .profile -print -quit) ]] || fail "profile migration was not backed up"
[[ -n $(find "$DOTS_BACKUP_ROOT" -type f -name .bashrc -print -quit) ]] || fail "bashrc migration was not backed up"
printf 'ok - profile selection and legacy migration\n'

# An existing login file that sources bashrc must not gain a duplicate source.
reset_case existing-login
printf 'if [ "$BASH" ]; then\n  . ~/.bashrc\nfi\n. ~/dots/10-profile\n' > "$HOME/.profile"
printf '# existing bashrc\n' > "$HOME/.bashrc"
install_shell_config
assert_no_conflicts
configure_shell_startup
configure_shell_startup
IFS= read -r first_line < "$HOME/.profile"
[[ "$first_line" == '[ -r "$HOME/.config/dots/profile.sh" ] && . "$HOME/.config/dots/profile.sh"' ]] || fail "profile was not initialized before bashrc"
[[ $(grep -cE '^[[:space:]]*(\.|source)[[:space:]]+[^#]*\.bashrc' "$HOME/.profile") -eq 1 ]] || fail "bashrc source was duplicated"
[[ $(grep -cF '. "$HOME/.config/dots/bashrc.sh"' "$HOME/.bashrc") -eq 1 ]] || fail "managed bashrc source was duplicated"
printf 'ok - existing login bashrc detection and ordering\n'

# Migration through a symlinked rc file must preserve the link and edit its target.
reset_case symlink-migration
mkdir -p "$CASE_HOME/actual"
printf '# keep symlink target\n. ~/dots/20-bashrc-brew\n' > "$CASE_HOME/actual/bashrc"
ln -s "$CASE_HOME/actual/bashrc" "$HOME/.bashrc"
install_shell_config
assert_no_conflicts
configure_shell_startup
[[ -L "$HOME/.bashrc" ]] || fail "symlinked bashrc was replaced"
assert_contains "$CASE_HOME/actual/bashrc" '# keep symlink target'
assert_not_contains "$CASE_HOME/actual/bashrc" '. ~/dots/20-bashrc-brew'
printf 'ok - symlinked rc migration\n'

# Managed links update; unexpected files still conflict and require --force.
reset_case links
mkdir -p "$DOTS_DATA_HOME/tools/demo/v1" "$DOTS_DATA_HOME/tools/demo/v2" "$DOTS_BIN_HOME"
printf 'one\n' > "$DOTS_DATA_HOME/tools/demo/v1/demo"
printf 'two\n' > "$DOTS_DATA_HOME/tools/demo/v2/demo"
ensure_symlink "$DOTS_DATA_HOME/tools/demo/v1/demo" "$DOTS_BIN_HOME/demo" "$DOTS_DATA_HOME/tools"
ensure_symlink "$DOTS_DATA_HOME/tools/demo/v2/demo" "$DOTS_BIN_HOME/demo" "$DOTS_DATA_HOME/tools"
[[ $(readlink "$DOTS_BIN_HOME/demo") == "$DOTS_DATA_HOME/tools/demo/v2/demo" ]] || fail "managed link did not update"
printf 'user file\n' > "$DOTS_BIN_HOME/other"
ensure_symlink "$DOTS_DATA_HOME/tools/demo/v1/demo" "$DOTS_BIN_HOME/other" "$DOTS_DATA_HOME/tools"
(( CONFIG_CONFLICTS == 1 )) || fail "symlink conflict was not recorded"
assert_contains "$DOTS_BIN_HOME/other" 'user file'
CONFIG_CONFLICTS=0
FORCE=1
ensure_symlink "$DOTS_DATA_HOME/tools/demo/v1/demo" "$DOTS_BIN_HOME/other" "$DOTS_DATA_HOME/tools"
[[ -L "$DOTS_BIN_HOME/other" ]] || fail "force did not replace conflicting file with link"
printf 'ok - managed and conflicting symlinks\n'

# Check all supported checksum formats and reject a mismatch.
reset_case checksums
printf 'abc\n' > "$CASE_HOME/artifact"
hash=$(sha256sum "$CASE_HOME/artifact" | awk '{print $1}')
printf '%s  %s\n' "$hash" artifact > "$CASE_HOME/standard"
printf '%s\n' "$hash" > "$CASE_HOME/raw"
printf 'SHA-256\n' > "$CASE_HOME/yq.hashes_order"
printf 'artifact  %s\n' "$hash" > "$CASE_HOME/yq"
verify_checksum "$CASE_HOME/artifact" "$CASE_HOME/standard" artifact standard
verify_checksum "$CASE_HOME/artifact" "$CASE_HOME/raw" artifact raw
verify_checksum "$CASE_HOME/artifact" "$CASE_HOME/yq" artifact yq
printf 'changed\n' >> "$CASE_HOME/artifact"
if verify_checksum "$CASE_HOME/artifact" "$CASE_HOME/raw" artifact raw; then
    fail "checksum mismatch was accepted"
fi
printf 'ok - checksum formats and mismatch rejection\n'

# Install raw and tar.gz fixtures through file:// URLs, then verify reruns and updates.
reset_case archive
fixture="$CASE_HOME/fixture"
mkdir -p "$fixture"
printf '#!/usr/bin/env bash\nprintf "mock 1.0\\n"\n' > "$fixture/mock"
chmod +x "$fixture/mock"
hash=$(sha256sum "$fixture/mock" | awk '{print $1}')
printf '%s\n' "$hash" > "$fixture/checksum"
install_archive_tool mock v1 "file://$fixture/mock" raw mock mock "file://$fixture/checksum" raw
[[ -x "$DOTS_DATA_HOME/tools/mock/v1/mock" ]] || fail "raw tool was not installed"
[[ $(readlink "$DOTS_BIN_HOME/mock") == "$DOTS_DATA_HOME/tools/mock/v1/mock" ]] || fail "raw tool link is wrong"
rm -f "$fixture/mock" "$fixture/checksum"
install_archive_tool mock v1 "file://$fixture/mock" raw mock mock "file://$fixture/checksum" raw
printf '#!/usr/bin/env bash\nprintf "mock 2.0\\n"\n' > "$fixture/mock"
chmod +x "$fixture/mock"
hash=$(sha256sum "$fixture/mock" | awk '{print $1}')
printf '%s\n' "$hash" > "$fixture/checksum"
install_archive_tool mock v2 "file://$fixture/mock" raw mock mock "file://$fixture/checksum" raw
[[ $(readlink "$DOTS_BIN_HOME/mock") == "$DOTS_DATA_HOME/tools/mock/v2/mock" ]] || fail "tool update did not move link"
mkdir -p "$fixture/package"
printf '#!/usr/bin/env bash\nprintf "difft fixture 1.0\\n"\n' > "$fixture/package/difft"
chmod +x "$fixture/package/difft"
tar -czf "$fixture/difft.tar.gz" -C "$fixture/package" difft
install_archive_tool difftastic 1.0 "file://$fixture/difft.tar.gz" tar.gz difft difft
[[ -x "$DOTS_DATA_HOME/tools/difftastic/1.0/difft" ]] || fail "tar tool was not installed"
printf 'ok - raw/tar installation, rerun, and managed updates\n'

# Login/non-login and interactive/non-interactive shell behavior.
reset_case shell
install_shell_config
assert_no_conflicts
configure_shell_startup
mkdir -p "$CASE_HOME/mock-bin"
printf '#!/usr/bin/env bash\nprintf "called\\n" >> "$STARSHIP_LOG"\nprintf "export STARSHIP_TEST_INIT=1\\n"\n' > "$CASE_HOME/mock-bin/starship"
chmod +x "$CASE_HOME/mock-bin/starship"
log="$CASE_HOME/starship.log"
output=$(HOME="$HOME" PATH="$CASE_HOME/mock-bin:/usr/bin:/bin" STARSHIP_LOG="$log" \
    bash -c '. "$HOME/.bash_profile"; . "$HOME/.bashrc"' 2>&1)
[[ -z "$output" ]] || fail "non-interactive shell produced output: $output"
[[ ! -e "$log" ]] || fail "Starship ran for a non-interactive shell"
HOME="$HOME" PATH="/usr/bin:/bin" bash -c '
    . "$HOME/.config/dots/profile.sh"
    . "$HOME/.config/dots/profile.sh"
    [[ "$LESS" == "-SRXF" && "$FUZZYCD_MODE" == i ]]
    [[ $(printf "%s" "$PATH" | tr ":" "\n" | grep -cxF "$HOME/.local/bin") -eq 1 ]]
' || fail "profile environment/PATH deduplication failed"
HOME="$HOME" PATH="$CASE_HOME/mock-bin:/usr/bin:/bin" STARSHIP_LOG="$log" \
    bash -i -c '[[ ${STARSHIP_TEST_INIT:-} == 1 ]] && alias wnbdots >/dev/null' >/dev/null 2>&1 \
    || fail "interactive bash did not load Starship and aliases"
[[ -e "$log" ]] || fail "interactive Starship mock was not called"
printf 'ok - bash startup contexts\n'

printf 'All isolated tests passed.\n'
