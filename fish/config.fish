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
    # zoxide 0.9.8 copies cd from $__fish_data_dir/functions/cd.fish, which
    # Fedora's fish 4.9 no longer ships (its functions are embedded in the
    # binary). Define the copy first so zoxide's init skips the file read.
    if not test -f $__fish_data_dir/functions/cd.fish
        status get-file functions/cd.fish \
            | string replace --regex -- '^function cd\s' 'function __zoxide_cd_internal ' \
            | source
    end
    zoxide init fish | source
end


# Added by Antigravity CLI installer
set -gx PATH $HOME/.local/bin $PATH

set -gx ANDROID_HOME $HOME/Android/Sdk
fish_add_path $ANDROID_HOME/cmdline-tools/latest/bin $ANDROID_HOME/platform-tools $ANDROID_HOME/emulator $ANDROID_HOME/build-tools/36.0.0
