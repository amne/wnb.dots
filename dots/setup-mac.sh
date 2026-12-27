#!/usr/bin/env bash
set -Eeuo pipefail

DOTS_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
TMUX_FLAVOR=mac
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/common.sh"
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/config.sh"
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/packages-mac.sh"

usage() {
    printf 'Usage: %s [--force]\n' "${0##*/}"
    printf '  --force  back up and replace conflicting managed files/links\n'
    printf '  -h, --help  show this help\n'
}

FORCE=0
CONFIG_CONFLICTS=0
BACKUP_COUNT=0
LAST_BACKUP=""
while (( $# > 0 )); do
    case "$1" in
        --force) FORCE=1 ;;
        -h|--help) usage; exit 0 ;;
        *) usage >&2; die "unknown argument: $1" ;;
    esac
    shift
done

[[ $(uname -s) == Darwin ]] || die "setup-mac.sh supports macOS only"
(( EUID != 0 )) || die "setup-mac.sh must run as a regular user; Homebrew refuses root"
initialize_common
install_shell_config
assert_no_conflicts
configure_shell_startup
install_mac_packages
assert_no_conflicts

info "macOS setup complete for $HOME"
