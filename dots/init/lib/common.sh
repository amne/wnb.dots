# Shared helpers for setup-linux.sh and setup-mac.sh.
# This file is sourced, not executed.

have() {
    command -v "$1" >/dev/null 2>&1
}

info() {
    printf '==> %s\n' "$*"
}

warn() {
    printf 'warning: %s\n' "$*" >&2
}

error() {
    printf 'error: %s\n' "$*" >&2
}

die() {
    error "$*"
    exit 1
}

path_exists() {
    [[ -e "$1" || -L "$1" ]]
}

# Set HOME from the effective user's passwd entry, not from inherited sudo/tmux
# state. DOTS_HOME is an explicit override useful for isolated tests.
initialize_common() {
    local uid user detected_home=""
    uid=$(id -u)
    user=$(id -un)

    case "$(uname -s)" in
        Darwin)
            if have dscl; then
                detected_home=$(dscl . -read "/Users/$user" NFSHomeDirectory 2>/dev/null | awk 'NR == 1 {print $2}')
            fi
            ;;
        Linux)
            if have getent; then
                detected_home=$(getent passwd "$uid" 2>/dev/null | awk -F: 'NR == 1 {print $6}')
            fi
            ;;
    esac

    DOTS_HOME=${DOTS_HOME:-${detected_home:-$HOME}}
    [[ -n "$DOTS_HOME" ]] || die "could not determine the current user's home directory"
    HOME=$DOTS_HOME
    export HOME DOTS_HOME
}

# Derive privilege from the effective UID on every call. Deliberately ignore any
# inherited SUDO variable.
run_root() {
    if (( EUID == 0 )); then
        "$@"
    else
        have sudo || die "this step requires root; run as root or install/configure sudo"
        sudo "$@"
    fi
}

ensure_root_privilege() {
    if (( EUID != 0 )); then
        have sudo || die "missing system packages require root or sudo"
        sudo -v
    fi
}

require_debian_linux() {
    [[ $(uname -s) == Linux ]] || die "setup-linux.sh supports Linux only"
    [[ -r /etc/os-release ]] || die "cannot identify this Linux distribution"
    have apt-get || die "apt-get is required on Debian-based Linux"
    have dpkg-query || die "dpkg-query is required on Debian-based Linux"

    local ID="" ID_LIKE=""
    # shellcheck disable=SC1091
    . /etc/os-release
    case " $ID $ID_LIKE " in
        *" debian "*|*" ubuntu "*) ;;
        *) die "this setup supports Debian-based distributions only (ID=$ID ID_LIKE=$ID_LIKE)" ;;
    esac
}

dots_data_home() {
    printf '%s\n' "${DOTS_DATA_HOME:-$HOME/.local/share/dots}"
}

dots_bin_home() {
    printf '%s\n' "${DOTS_BIN_HOME:-$HOME/.local/bin}"
}
