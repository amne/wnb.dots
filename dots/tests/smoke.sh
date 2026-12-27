#!/usr/bin/env bash
set -Eeuo pipefail

DOTS_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
missing=0

while IFS= read -r -d '' file; do
    bash -n "$file"
done < <(find "$DOTS_ROOT" -type f \( -name '*.sh' -o -path "$DOTS_ROOT/bin/tmx" \) -print0)
printf 'ok - bash syntax\n'

for specification in \
    'jq|--version' 'yq|--version' 'xq|--version' 'rg|--version' \
    'difft|--version' 'gpg|--version' 'starship|--version' \
    'nvim|--version' 'fd|--version' 'fzf|--version' 'tmux|-V'; do
    IFS='|' read -r command argument <<< "$specification"
    if ! command -v "$command" >/dev/null 2>&1; then
        printf 'not ok - missing command: %s\n' "$command" >&2
        missing=1
        continue
    fi
    if ! "$command" "$argument" >/dev/null 2>&1; then
        printf 'not ok - command failed: %s %s\n' "$command" "$argument" >&2
        missing=1
        continue
    fi
    printf 'ok - %s\n' "$command"
done

if command -v tmux >/dev/null 2>&1 && [[ -f "$HOME/.tmux.conf" ]]; then
    tmux_socket="dots-smoke-$$"
    if tmux_output=$(tmux -L "$tmux_socket" -f "$HOME/.tmux.conf" \
        new-session -d -s dots-smoke 2>&1) && \
        tmux -L "$tmux_socket" show-options -g mouse 2>/dev/null | grep -q '^mouse on$'; then
        printf 'ok - tmux configuration parses in an isolated server\n'
    else
        printf 'not ok - tmux configuration: %s\n' "$tmux_output" >&2
        missing=1
    fi
    tmux -L "$tmux_socket" kill-server >/dev/null 2>&1 || true
elif command -v tmux >/dev/null 2>&1; then
    printf 'not ok - missing tmux config: %s\n' "$HOME/.tmux.conf" >&2
    missing=1
fi

if command -v yq >/dev/null 2>&1; then
    yq_version=$(yq --version 2>&1)
    if [[ "$yq_version" != *'https://github.com/mikefarah/yq/'* ]]; then
        printf 'not ok - yq is not Mike Farah yq: %s\n' "$yq_version" >&2
        missing=1
    else
        printf 'ok - yq identity (Mike Farah)\n'
    fi
fi

if command -v starship >/dev/null 2>&1; then
    starship init bash >/dev/null
    starship init bash --print-full-init >/dev/null
    printf 'ok - starship bash initialization\n'
fi

if (( missing != 0 )); then
    printf 'Smoke tests failed; run the appropriate setup script and rerun.\n' >&2
    exit 1
fi
printf 'All installed-command smoke tests passed.\n'
