#!/usr/bin/env bash
set -Eeuo pipefail

DOTS_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
TMUX_FLAVOR=linux
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/common.sh"
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/config.sh"
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/packages-linux.sh"
# shellcheck disable=SC1091
. "$DOTS_ROOT/init/lib/upstream-linux.sh"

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

initialize_common
require_debian_linux
install_shell_config
assert_no_conflicts
configure_shell_startup
install_linux_packages
install_upstream_tools
ensure_fd_link
assert_no_conflicts

info "Linux setup complete for $HOME"
