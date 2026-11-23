[[ $- != *i* ]] && return
export PATH="$PATH:$HOME/.local/bin:/opt/homebrew/opt/mise/bin:/usr/local/opt/mise/bin"
command -v mise >/dev/null 2>&1 && eval "$(mise activate bash)"
[ -f /etc/bashrc ] && . /etc/bashrc
command -v fish >/dev/null 2>&1 && exec fish


# Added by Antigravity CLI installer
export PATH="$HOME/.local/bin:$PATH"

# clauth completions
source "/home/joao/.clauth/completions/clauth.bash"


# Added by Antigravity CLI installer
export PATH="/home/joao/.local/bin:$PATH"
