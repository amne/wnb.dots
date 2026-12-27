# Debian/apt package installation. This file is sourced, not executed.

install_linux_packages() {
    local packages=(
        build-essential procps curl file git zip ca-certificates
        jq ripgrep gnupg fd-find fzf tmux
    )
    local missing=() package

    for package in "${packages[@]}"; do
        if ! dpkg-query -W -f='${Status}' "$package" 2>/dev/null | \
            grep -q '^install ok installed$'; then
            missing+=("$package")
        fi
    done

    if (( ${#missing[@]} == 0 )); then
        info "apt packages are already installed"
        return 0
    fi

    ensure_root_privilege
    info "installing missing apt packages: ${missing[*]}"
    run_root apt-get update
    run_root env DEBIAN_FRONTEND=noninteractive \
        apt-get install -y --no-install-recommends "${missing[@]}"
}
