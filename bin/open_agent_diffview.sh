#!/bin/sh
# Open the focused tab's nvim sidebar and show the agent session's changes in
# Diffview. Falls back to the working tree when no session marker exists.
set -eu

herdr="${HERDR_BIN_PATH:-herdr}"
runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

sidebar_in_tab() {
	"$herdr" pane list |
		jq -r --arg tab "$1" \
			'.result.panes[] | select(.label == "nvim sidebar" and .tab_id == $tab) | .pane_id' |
		head -n 1
}

current=$("$herdr" pane current --current)
tab_id=$(printf '%s' "$current" | jq -r '.result.pane.tab_id')
tab_slug=$(printf '%s' "$tab_id" | tr ':' '_')
socket="$runtime_dir/herdr-nvim/$tab_slug.sock"

sidebar=$(sidebar_in_tab "$tab_id")

if [ -z "$sidebar" ]; then
	"$herdr" plugin action invoke chmarax.herdr-nvim.toggle --plugin chmarax.herdr-nvim >/dev/null || true
fi

attempt=0
while [ "$attempt" -lt 100 ]; do
	if [ -n "$sidebar" ] && [ -S "$socket" ]; then
		break
	fi
	sleep 0.1
	sidebar=$(sidebar_in_tab "$tab_id")
	attempt=$((attempt + 1))
done

if [ ! -S "$socket" ]; then
	notify-send "herdr-nvim" "The nvim sidebar daemon did not become available."
	exit 1
fi

# The daemon is a headless nvim; evaluating through RPC is independent of the
# current mode and buffer, unlike typing into the terminal.
if ! nvim --server "$socket" --remote-expr "luaeval(\"dofile(vim.fn.stdpath('config') .. '/lua/agent-session-diff.lua').open()\")" >/dev/null; then
	notify-send "herdr-nvim" "Could not reach the sidebar nvim."
	exit 1
fi

# The sidebar occupies the right half; go there unless the toggle already did.
if [ -n "$sidebar" ]; then
	focused=$("$herdr" pane current --current | jq -r '.result.pane.pane_id')
	if [ "$focused" != "$sidebar" ]; then
		"$herdr" pane focus --current --direction right >/dev/null 2>&1 || true
	fi
fi
