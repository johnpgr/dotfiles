#!/bin/sh
# Toggle the focused tab's nvim sidebar. On open, point the sidebar at the
# repository the focused pane works in, which for a coding agent is where the
# agent is working now rather than where its process started.
#
# herdr-nvim alone cannot do this: it starts the tab's nvim in the workspace
# directory, keeps that nvim alive for the life of the tab, and the rooter then
# holds nvim at the root of whichever buffer was last current. A Claude Code
# process also keeps its own cwd at the repository root while it works in a
# worktree under .claude/worktrees, so the session transcript is the only
# record of where it went.
set -eu

herdr="${HERDR_BIN_PATH:-herdr}"
runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

sidebar_in_tab() {
	"$herdr" pane list |
		jq -r --arg tab "$1" \
			'.result.panes[] | select(.label == "nvim sidebar" and .tab_id == $tab) | .pane_id' |
		head -n 1
}

git_common_dir() {
	git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true
}

current=$("$herdr" pane current --current)
tab_id=$(printf '%s' "$current" | jq -r '.result.pane.tab_id')
pane_cwd=$(printf '%s' "$current" | jq -r '.result.pane.foreground_cwd // .result.pane.cwd')
agent=$(printf '%s' "$current" | jq -r '.result.pane.agent // empty')
session_id=$(printf '%s' "$current" | jq -r '.result.pane.agent_session.value // empty')
tab_slug=$(printf '%s' "$tab_id" | tr ':' '_')
socket="$runtime_dir/herdr-nvim/$tab_slug.sock"

if [ -n "$(sidebar_in_tab "$tab_id")" ]; then
	exec "$herdr" plugin action invoke chmarax.herdr-nvim.toggle --plugin chmarax.herdr-nvim
fi

target=$pane_cwd

if [ "$agent" = claude ] && [ -n "$session_id" ]; then
	session_file=$(ls "$HOME"/.claude/projects/*/"$session_id".jsonl 2>/dev/null | head -n 1 || true)

	if [ -n "$session_file" ]; then
		# The transcript is being appended to; fromjson? skips a partial last line.
		session_cwd=$(tac "$session_file" | jq -rR 'fromjson? | .cwd // empty' | head -n 1)

		# A cd that persisted in the agent's shell is the strongest signal.
		# Without one, the agent works by absolute path: follow its latest edit,
		# but only into a worktree of the same repository, so an edit to some
		# unrelated config file does not move the sidebar out of the project.
		if [ -n "$session_cwd" ] && [ "$session_cwd" != "$pane_cwd" ] && [ -d "$session_cwd" ]; then
			target=$session_cwd
		else
			edited=$(tac "$session_file" | jq -rR '
				fromjson? | select(.type == "assistant") | .message.content[]?
				| select(.type == "tool_use" and (.name | IN("Edit", "Write", "MultiEdit", "NotebookEdit")))
				| .input.file_path // .input.notebook_path // empty' | head -n 1)
			edited_dir=$(dirname "${edited:-/nonexistent/file}")

			if [ -d "$edited_dir" ] && [ -n "$(git_common_dir "$pane_cwd")" ] &&
				[ "$(git_common_dir "$edited_dir")" = "$(git_common_dir "$pane_cwd")" ]; then
				target=$edited_dir
			fi
		fi
	fi
fi

root=$(git -C "$target" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$target")

"$herdr" plugin action invoke chmarax.herdr-nvim.toggle --plugin chmarax.herdr-nvim >/dev/null

attempt=0
while [ ! -S "$socket" ] && [ "$attempt" -lt 100 ]; do
	sleep 0.1
	attempt=$((attempt + 1))
done

if [ ! -S "$socket" ]; then
	notify-send "herdr-nvim" "The nvim sidebar daemon did not become available."
	exit 1
fi

# Opening the root in oil makes the rooter settle on it; checktime reloads
# buffers that a branch switch in the same directory changed on disk.
escaped_root=$(printf '%s' "$root" | sed "s/'/''/g")
nvim --server "$socket" --remote-expr "luaeval('(function(root)
	local real = vim.uv.fs_realpath
	if real(vim.fn.getcwd()) ~= real(root) then
		vim.fn.chdir(root)
		vim.cmd.edit(vim.fn.fnameescape(root))
	end
	vim.cmd.checktime()
end)(_A)', '$escaped_root')" >/dev/null ||
	notify-send "herdr-nvim" "Could not move the sidebar nvim to $root."
