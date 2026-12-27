# Interactive bash configuration. This file is sourced by ~/.bashrc.

case $- in
    *i*) ;;
    *) return 0 2>/dev/null || exit 0 ;;
esac

if command -v starship >/dev/null 2>&1; then
    eval "$(starship init bash)"
fi

if [ -r "$HOME/.config/dots/aliases.sh" ]; then
    . "$HOME/.config/dots/aliases.sh"
fi

if command -v tty >/dev/null 2>&1; then
    if GPG_TTY=$(tty 2>/dev/null); then
        export GPG_TTY
    fi
fi

return 0
