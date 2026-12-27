# macOS/Homebrew package installation. This file is sourced, not executed.

load_mac_brew() {
    local brew_binary=""
    if have brew; then
        brew_binary=$(command -v brew)
    elif [[ -x /opt/homebrew/bin/brew ]]; then
        brew_binary=/opt/homebrew/bin/brew
    elif [[ -x /usr/local/bin/brew ]]; then
        brew_binary=/usr/local/bin/brew
    else
        die "Homebrew is not available"
    fi
    # shellcheck disable=SC1090
    eval "$("$brew_binary" shellenv)"
}

bootstrap_mac_brew() {
    local installer
    (( EUID != 0 )) || die "Homebrew must be installed as a regular user, not root"
    have curl || die "curl is required to download the Homebrew installer"

    info "downloading the official Homebrew installer"
    installer=$(mktemp "${TMPDIR:-/tmp}/homebrew-install.XXXXXX")
    if ! curl -fsSL --retry 3 --connect-timeout 15 \
        https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh \
        -o "$installer"; then
        rm -f "$installer"
        die "could not download the Homebrew installer"
    fi
    info "running the downloaded Homebrew installer (it may request sudo)"
    if ! NONINTERACTIVE=1 /bin/bash "$installer"; then
        rm -f "$installer"
        die "Homebrew installation failed"
    fi
    rm -f "$installer"
    load_mac_brew
}

install_mac_packages() {
    local formulae=(jq yq xq ripgrep difftastic gnupg starship neovim fd fzf tmux)
    local missing=() formula

    (( EUID != 0 )) || die "setup-mac.sh must run as a regular user"
    if ! have brew && [[ ! -x /opt/homebrew/bin/brew && ! -x /usr/local/bin/brew ]]; then
        bootstrap_mac_brew
    else
        load_mac_brew
    fi

    if brew list --versions python-yq >/dev/null 2>&1; then
        die "python-yq conflicts with the requested yq/xq tools; uninstall it manually with 'brew uninstall python-yq' and rerun"
    fi

    for formula in "${formulae[@]}"; do
        if ! brew list --versions "$formula" >/dev/null 2>&1; then
            missing+=("$formula")
        fi
    done
    if (( ${#missing[@]} == 0 )); then
        info "Homebrew formulae are already installed"
        return 0
    fi

    info "installing missing Homebrew formulae: ${missing[*]}"
    brew install "${missing[@]}"
}
