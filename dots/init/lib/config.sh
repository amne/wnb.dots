# Idempotent configuration installation and backup helpers.
# This file is sourced, not executed.

CONFIG_CONFLICTS=${CONFIG_CONFLICTS:-0}
BACKUP_COUNT=${BACKUP_COUNT:-0}
FORCE=${FORCE:-0}
LAST_BACKUP=""

ensure_line() {
    local file=$1 line=$2
    mkdir -p "$(dirname "$file")"
    touch "$file"
    if ! grep -qxF -- "$line" "$file"; then
        printf '%s\n' "$line" >> "$file"
    fi
}

ensure_line_at_top() {
    local file=$1 line=$2 target first current temporary filtered
    if [[ -L "$file" ]]; then
        target=$(readlink "$file")
        [[ "$target" == /* ]] || target="$(dirname "$file")/$target"
        ensure_line_at_top "$target" "$line"
        return 0
    fi
    mkdir -p "$(dirname "$file")"
    touch "$file"
    first=""
    IFS= read -r first < "$file" || true
    [[ "$first" == "$line" ]] && return 0

    temporary=$(mktemp "$file.top.XXXXXX")
    filtered=$(mktemp "$file.top-filter.XXXXXX")
    cp -p "$file" "$temporary"
    printf '%s\n' "$line" > "$filtered"
    while IFS= read -r current || [[ -n "$current" ]]; do
        if [[ "$current" != "$line" ]]; then
            printf '%s\n' "$current" >> "$filtered"
        fi
    done < "$file"
    cat "$filtered" > "$temporary"
    rm -f "$filtered"
    mv "$temporary" "$file"
}

login_sources_bashrc() {
    local file=$1
    [[ -f "$file" ]] || return 1
    # Match direct and &&-conditional source commands, but not comments.
    grep -Eq '^[[:space:]]*([^#]*&&[[:space:]]*)?(\.|source)[[:space:]]+[^#]*\.bashrc' "$file"
}

backup_existing() {
    local destination=$1 backup_root backup_dir
    backup_root=${DOTS_BACKUP_ROOT:-$(dots_data_home)/backups}
    BACKUP_COUNT=$((BACKUP_COUNT + 1))
    backup_dir="$backup_root/$(date +%Y%m%d-%H%M%S)-$$-$BACKUP_COUNT"
    LAST_BACKUP="$backup_dir/${destination#/}"

    mkdir -p "$(dirname "$LAST_BACKUP")"
    mv "$destination" "$LAST_BACKUP"
    info "backed up $destination to $LAST_BACKUP"
}

record_conflict() {
    CONFIG_CONFLICTS=$((CONFIG_CONFLICTS + 1))
    warn "preserving conflicting $1 (rerun with --force to back up and replace it)"
}

assert_no_conflicts() {
    if (( CONFIG_CONFLICTS > 0 )); then
        die "$CONFIG_CONFLICTS configuration conflict(s) preserved; no conflicting file was overwritten"
    fi
}

install_config() {
    local source=$1 destination=$2 mode=${3:-644}
    local temporary=""
    LAST_BACKUP=""
    [[ -f "$source" ]] || die "missing source configuration: $source"
    mkdir -p "$(dirname "$destination")"

    if path_exists "$destination"; then
        if [[ -f "$destination" && ! -L "$destination" ]] && cmp -s "$source" "$destination"; then
            info "unchanged $destination"
            return 0
        fi
        if (( FORCE == 0 )); then
            record_conflict "$destination"
            return 0
        fi
    fi

    temporary=$(mktemp "$destination.tmp.XXXXXX")
    if ! cp "$source" "$temporary"; then
        rm -f "$temporary"
        die "could not copy $source"
    fi
    chmod "$mode" "$temporary"

    if path_exists "$destination"; then
        backup_existing "$destination"
        if ! mv "$temporary" "$destination"; then
            mv "$LAST_BACKUP" "$destination"
            rm -f "$temporary"
            die "could not install $destination; restored the backup"
        fi
    else
        mv "$temporary" "$destination"
    fi
    info "installed $destination"
}

ensure_symlink() {
    local target=$1 link=$2 managed_prefix=${3:-} temporary="" current=""
    LAST_BACKUP=""
    [[ -e "$target" ]] || die "symlink target does not exist: $target"
    mkdir -p "$(dirname "$link")"

    if [[ -L "$link" ]]; then
        current=$(readlink "$link")
        if [[ "$current" == "$target" ]]; then
            info "unchanged $link"
            return 0
        fi
        # Links into our versioned tool directory are managed state. Updates are
        # safe without --force because the previous version remains installed.
        if [[ -n "$managed_prefix" && "$current" == "$managed_prefix"/* ]]; then
            temporary=$(mktemp "$link.tmp.XXXXXX")
            rm -f "$temporary"
            if ! ln -s "$target" "$temporary" || ! mv "$temporary" "$link"; then
                rm -f "$temporary"
                die "could not update managed symlink $link"
            fi
            info "updated $link -> $target"
            return 0
        fi
    fi
    if path_exists "$link"; then
        if (( FORCE == 0 )); then
            record_conflict "$link"
            return 0
        fi
        backup_existing "$link"
    fi

    temporary=$(mktemp "$link.tmp.XXXXXX")
    rm -f "$temporary"
    if ! ln -s "$target" "$temporary" || ! mv "$temporary" "$link"; then
        rm -f "$temporary"
        if [[ -n "$LAST_BACKUP" ]] && path_exists "$LAST_BACKUP" && ! path_exists "$link"; then
            mv "$LAST_BACKUP" "$link"
        fi
        die "could not create symlink $link"
    fi
    info "linked $link -> $target"
}

install_tmux_config() {
    case "${TMUX_FLAVOR:-}" in
        linux|mac) ;;
        *) die "TMUX_FLAVOR must be set to linux or mac" ;;
    esac
    install_config "$DOTS_ROOT/etc/tmux/common.conf" "$HOME/.config/dots/tmux/common.conf" 644
    install_config "$DOTS_ROOT/etc/tmux/$TMUX_FLAVOR.conf" "$HOME/.config/dots/tmux/os.conf" 644
    install_config "$DOTS_ROOT/etc/tmux/root.conf" "$HOME/.tmux.conf" 644
}

install_shell_config() {
    install_config "$DOTS_ROOT/shell/profile.sh" "$HOME/.config/dots/profile.sh" 644
    install_config "$DOTS_ROOT/shell/bashrc.sh" "$HOME/.config/dots/bashrc.sh" 644
    install_config "$DOTS_ROOT/shell/aliases.sh" "$HOME/.config/dots/aliases.sh" 644
    install_config "$DOTS_ROOT/etc/starship.toml" "$HOME/.config/starship.toml" 644
    install_tmux_config
    install_config "$DOTS_ROOT/bin/tmx" "$HOME/.local/bin/tmx" 755
}

remove_exact_lines() {
    local file=$1
    shift
    local lines=("$@") current line skip temporary filtered target
    if [[ -L "$file" ]]; then
        target=$(readlink "$file")
        [[ "$target" == /* ]] || target="$(dirname "$file")/$target"
        remove_exact_lines "$target" "$@"
        return 0
    fi
    [[ -f "$file" ]] || return 0

    local found=0
    for line in "${lines[@]}"; do
        if grep -qxF -- "$line" "$file"; then
            found=1
            break
        fi
    done
    (( found == 1 )) || return 0

    temporary=$(mktemp "$file.migrate.XXXXXX")
    filtered=$(mktemp "$file.filter.XXXXXX")
    cp -p "$file" "$temporary"
    : > "$filtered"
    while IFS= read -r current || [[ -n "$current" ]]; do
        skip=0
        for line in "${lines[@]}"; do
            if [[ "$current" == "$line" ]]; then
                skip=1
                break
            fi
        done
        if (( skip == 0 )); then
            printf '%s\n' "$current" >> "$filtered"
        fi
    done < "$file"
    cat "$filtered" > "$temporary"
    rm -f "$filtered"

    backup_existing "$file"
    if ! mv "$temporary" "$file"; then
        mv "$LAST_BACKUP" "$file"
        rm -f "$temporary"
        die "could not update $file; restored the backup"
    fi
    info "removed legacy dotfiles lines from $file"
}

configure_shell_startup() {
    local login_file
    if path_exists "$HOME/.bash_profile"; then
        login_file=$HOME/.bash_profile
    elif path_exists "$HOME/.profile"; then
        login_file=$HOME/.profile
    else
        login_file=$HOME/.bash_profile
    fi
    [[ ! -d "$login_file" ]] || die "login path is a directory: $login_file"

    # Environment must be initialized before an existing login file sources
    # bashrc. Avoid adding a second bashrc source when one already exists.
    ensure_line_at_top "$login_file" '[ -r "$HOME/.config/dots/profile.sh" ] && . "$HOME/.config/dots/profile.sh"'
    if ! login_sources_bashrc "$login_file"; then
        ensure_line "$login_file" 'case $- in *i*) [ -r "$HOME/.bashrc" ] && . "$HOME/.bashrc" ;; esac'
    fi
    ensure_line "$HOME/.bashrc" '[ -r "$HOME/.config/dots/bashrc.sh" ] && . "$HOME/.config/dots/bashrc.sh"'

    remove_exact_lines "$HOME/.bashrc" \
        '. ~/dots/20-bashrc-brew' \
        '. ~/dots/21-bashrc-rust' \
        '. ~/dots/23-bashrc-starship' \
        '. ~/dots/24-bashrc-mise' \
        '. ~/dots/30-bashrc-alias'
    remove_exact_lines "$login_file" '. ~/dots/10-profile'
}

ensure_fd_link() {
    local fdfind
    fdfind=$(command -v fdfind 2>/dev/null || true)
    [[ -n "$fdfind" ]] || die "fd-find is installed but fdfind was not found in PATH"
    ensure_symlink "$fdfind" "$(dots_bin_home)/fd"
}
