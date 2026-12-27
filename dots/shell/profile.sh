# Login-shell environment. This file is sourced by ~/.bash_profile or ~/.profile.

path_prepend() {
    case ":${PATH}:" in
        *":$1:"*) ;;
        *) PATH="$1${PATH:+:$PATH}" ;;
    esac
}

path_prepend "$HOME/bin"
path_prepend "$HOME/.local/bin"
export PATH
unset -f path_prepend

export LESS="-SRXF"
export FUZZYCD_MODE="i"
