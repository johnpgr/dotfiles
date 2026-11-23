set fish_greeting

# pinentry-curses needs the controlling terminal; WSL has no graphical prompt.
if status is-interactive
    set -gx GPG_TTY (tty)
end

if test -n "$SSH_CONNECTION"
    set -gx EDITOR vim
else
    set -gx EDITOR nvim
end

if command -v zoxide >/dev/null 2>&1
    zoxide init fish | source
end


# Added by Antigravity CLI installer
set -gx PATH $HOME/.local/bin $PATH

set -gx ANDROID_HOME $HOME/Android/Sdk
fish_add_path $ANDROID_HOME/cmdline-tools/latest/bin $ANDROID_HOME/platform-tools $ANDROID_HOME/emulator $ANDROID_HOME/build-tools/36.0.0


# Added by Antigravity CLI installer
set -gx PATH "/home/joao/.local/bin" $PATH
