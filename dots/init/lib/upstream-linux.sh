# Official per-user release installation for Debian-based Linux.
# This file is sourced, not executed.

download_file() {
    local url=$1 destination=$2
    if ! curl -fsSL --retry 3 --connect-timeout 15 "$url" -o "$destination"; then
        rm -f "$destination"
        error "download failed: $url"
        return 1
    fi
}

verify_checksum() {
    local archive=$1 checksum_file=$2 asset=$3 style=$4
    local expected actual
    case "$style" in
        standard)
            expected=$(awk -v asset="$asset" '$2 == asset {print $1; exit}' "$checksum_file")
            ;;
        raw)
            expected=$(awk 'NR == 1 {print $1; exit}' "$checksum_file")
            ;;
        yq)
            # yq publishes a multi-algorithm table. Select the SHA-256 column
            # using its companion order file, as its extract-checksum.sh does.
            local algorithm_line column
            algorithm_line=$(awk '$0 == "SHA-256" {print NR; exit}' "$checksum_file.hashes_order")
            [[ -n "$algorithm_line" ]] || { error "SHA-256 is missing from yq checksum order"; return 1; }
            column=$((algorithm_line + 1))
            expected=$(awk -v asset="$asset" -v column="$column" \
                '$1 == asset {print $column; exit}' "$checksum_file")
            ;;
        *)
            error "unknown checksum style: $style"
            return 1
            ;;
    esac

    if [[ ! "$expected" =~ ^[[:xdigit:]]{64}$ ]]; then
        error "no valid SHA-256 found for $asset in $checksum_file"
        return 1
    fi
    actual=$(sha256sum "$archive" | awk '{print $1}')
    expected=$(printf '%s' "$expected" | tr '[:upper:]' '[:lower:]')
    if [[ "$expected" != "$actual" ]]; then
        error "SHA-256 mismatch for $asset"
        return 1
    fi
    info "verified SHA-256 for $asset"
}

validate_tar_archive() {
    local archive=$1 entries entry
    if ! entries=$(tar -tzf "$archive"); then
        error "invalid gzip tar archive: $archive"
        return 1
    fi
    while IFS= read -r entry; do
        case "$entry" in
            /*|..|../*|*/..|*/../*)
                error "unsafe path in archive: $entry"
                return 1
                ;;
        esac
    done <<< "$entries"
}

# Arguments: tool version url raw|tar.gz binary-relative-path link-name
#            optional-checksum-url checksum-style(standard|raw|yq)
install_archive_tool() {
    local tool=$1 version=$2 url=$3 kind=$4 binary_relative=$5 link_name=$6
    local checksum_url=${7:-} checksum_style=${8:-}
    local tools_root bin_dir final binary link temporary archive candidate version_output

    [[ "$tool" =~ ^[a-z0-9-]+$ ]] || die "invalid tool name: $tool"
    [[ "$version" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]] || die "invalid version for $tool: $version"
    tools_root=$(dots_data_home)/tools
    bin_dir=$(dots_bin_home)
    final="$tools_root/$tool/$version"
    binary="$final/$binary_relative"
    link="$bin_dir/$link_name"

    if [[ -f "$final/.complete" && -x "$binary" ]]; then
        info "$tool $version is already installed"
        ensure_symlink "$binary" "$link" "$tools_root"
        return 0
    fi

    info "installing $tool $version for $(uname -m)"
    mkdir -p "$tools_root" "$bin_dir" "$(dirname "$final")"
    temporary=$(mktemp -d "$tools_root/.${tool}.tmp.XXXXXX")
    archive="$temporary/artifact"

    if ! download_file "$url" "$archive"; then
        rm -rf "$temporary"
        die "could not install $tool"
    fi
    if [[ -n "$checksum_url" ]]; then
        if ! download_file "$checksum_url" "$temporary/checksum"; then
            rm -rf "$temporary"
            die "checksum download failed for $tool"
        fi
        if [[ "$checksum_style" == yq ]] && \
           ! download_file "${checksum_url%/*}/checksums_hashes_order" "$temporary/checksum.hashes_order"; then
            rm -rf "$temporary"
            die "checksum order download failed for $tool"
        fi
        if ! verify_checksum "$archive" "$temporary/checksum" "${url##*/}" "$checksum_style"; then
            rm -rf "$temporary"
            die "checksum verification failed for $tool"
        fi
    else
        warn "$tool does not publish a checksum for this asset; using the versioned HTTPS release"
    fi

    mkdir -p "$temporary/extracted"
    case "$kind" in
        raw)
            if ! cp "$archive" "$temporary/extracted/$binary_relative"; then
                rm -rf "$temporary"
                die "could not unpack $tool"
            fi
            ;;
        tar.gz)
            if ! validate_tar_archive "$archive" || ! tar -xzf "$archive" -C "$temporary/extracted"; then
                rm -rf "$temporary"
                die "could not safely unpack $tool"
            fi
            ;;
        *)
            rm -rf "$temporary"
            die "unknown archive kind: $kind"
            ;;
    esac

    candidate="$temporary/extracted/$binary_relative"
    if [[ ! -f "$candidate" ]]; then
        rm -rf "$temporary"
        die "archive for $tool did not contain $binary_relative"
    fi
    chmod +x "$candidate"
    if ! version_output=$("$candidate" --version 2>&1); then
        rm -rf "$temporary"
        die "$tool binary failed --version; this distribution/architecture may be incompatible"
    fi

    if path_exists "$final"; then
        if [[ -L "$final" ]]; then
            rm -rf "$temporary"
            die "refusing to replace a symlinked tool directory: $final"
        fi
        rm -rf "$final"
    fi
    if ! mv "$temporary/extracted" "$final"; then
        rm -rf "$temporary"
        die "could not store $tool in $final"
    fi
    touch "$final/.complete"
    rm -rf "$temporary"

    ensure_symlink "$binary" "$link" "$tools_root"
    info "installed $tool $version: $(printf '%s\n' "$version_output" | head -n 1)"
}

resolve_neovim_version() {
    local requested=$1 effective version
    if [[ "$requested" != latest-stable ]]; then
        printf '%s\n' "$requested"
        return 0
    fi
    if ! effective=$(curl -fsSL --retry 3 --connect-timeout 15 -o /dev/null -w '%{url_effective}' \
        https://github.com/neovim/neovim/releases/latest); then
        die "could not resolve the latest stable Neovim release"
    fi
    version=${effective##*/}
    [[ "$version" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || \
        die "could not determine Neovim version from $effective"
    printf '%s\n' "$version"
}

install_upstream_tools() {
    local machine neovim_version xq_numeric
    # shellcheck disable=SC1091
    . "$DOTS_ROOT/init/tools-linux.conf"

    have curl || die "curl is required for upstream installations"
    have tar || die "tar is required for upstream installations"
    have sha256sum || die "sha256sum is required for checksum verification"

    machine=$(uname -m)
    case "$machine" in
        x86_64|amd64)
            UPSTREAM_ARCH=amd64
            NEOVIM_ARCH=x86_64
            STARSHIP_TARGET=x86_64-unknown-linux-gnu
            DIFFT_TARGET=x86_64-unknown-linux-gnu
            ;;
        arm64|aarch64)
            UPSTREAM_ARCH=arm64
            NEOVIM_ARCH=arm64
            STARSHIP_TARGET=aarch64-unknown-linux-musl
            DIFFT_TARGET=aarch64-unknown-linux-gnu
            ;;
        *)
            die "unsupported Linux architecture: $machine (supported: amd64/x86_64, arm64/aarch64)"
            ;;
    esac

    install_archive_tool yq "$YQ_VERSION" \
        "https://github.com/mikefarah/yq/releases/download/$YQ_VERSION/yq_linux_$UPSTREAM_ARCH" \
        raw yq yq \
        "https://github.com/mikefarah/yq/releases/download/$YQ_VERSION/checksums" yq

    install_archive_tool starship "$STARSHIP_VERSION" \
        "https://github.com/starship/starship/releases/download/$STARSHIP_VERSION/starship-$STARSHIP_TARGET.tar.gz" \
        tar.gz starship starship \
        "https://github.com/starship/starship/releases/download/$STARSHIP_VERSION/starship-$STARSHIP_TARGET.tar.gz.sha256" raw

    neovim_version=$(resolve_neovim_version "$NEOVIM_VERSION")
    install_archive_tool neovim "$neovim_version" \
        "https://github.com/neovim/neovim/releases/download/$neovim_version/nvim-linux-$NEOVIM_ARCH.tar.gz" \
        tar.gz "nvim-linux-$NEOVIM_ARCH/bin/nvim" nvim

    install_archive_tool difftastic "$DIFFT_VERSION" \
        "https://github.com/Wilfred/difftastic/releases/download/$DIFFT_VERSION/difft-$DIFFT_VERSION-$DIFFT_TARGET.tar.gz" \
        tar.gz difft difft

    xq_numeric=${XQ_VERSION#v}
    install_archive_tool xq "$XQ_VERSION" \
        "https://github.com/sibprogrammer/xq/releases/download/$XQ_VERSION/xq_${xq_numeric}_linux_$UPSTREAM_ARCH.tar.gz" \
        tar.gz xq xq \
        "https://github.com/sibprogrammer/xq/releases/download/$XQ_VERSION/checksums.txt" standard
}
