#!/usr/bin/env bash
# Makes the Claude desktop main window use the system titlebar and window decorations.
#
#   patch_claude_desktop_window_frame.sh [--restore]
#
# The main window is created with `titleBarStyle:"hidden"`, which hides the system
# titlebar on Linux and makes Electron draw its own minimize/maximize/close overlay.
# The replacement `frame:!0` has the same byte length, so app.asar keeps its header
# offsets and needs no repacking. The asar integrity fuse is only enforced by Electron
# on macOS and Windows, so the edited file loads on Linux.
#
# Run it again after every `claude-desktop-rpm update`: the update restores the
# original app.asar. The unmodified file is kept next to it as app.asar.original.
# Restart Claude afterwards; a running instance keeps the old file open.
set -euo pipefail

asar_file="${CLAUDE_DESKTOP_PREFIX:-$HOME/.local}/lib/claude-desktop/resources/app.asar"
backup_file="$asar_file.original"

if [[ "${1:-}" == "--restore" ]]; then
  cp --reflink=auto "$backup_file" "$asar_file.tmp"
  mv "$asar_file.tmp" "$asar_file"
  exit 0
fi

python3 -I - "$asar_file" "$backup_file" <<'PYTHON'
import os
import re
import shutil
import sys

asar_file, backup_file = sys.argv[1:3]

with open(asar_file, "rb") as handle:
    content = handle.read()

# The main window options are the only ones followed by the mainWindow.js preload.
# Identifiers are minified and change between releases, so they are matched loosely.
pattern = re.compile(
    rb'titleBarStyle:"hidden"(,icon:[^{}]*?,webPreferences:\{preload:[^{}]*?mainWindow\.js)'
)
matches = pattern.findall(content)

if len(matches) == 0:
    if re.search(rb"frame:!0 {14},icon:", content):
        print("already patched")
        sys.exit(0)
    sys.exit("main window options not found: the bundle changed, update the pattern")

if len(matches) > 1:
    sys.exit(f"{len(matches)} matches, expected exactly one")

replacement = b"frame:!0" + b" " * (len(b'titleBarStyle:"hidden"') - len(b"frame:!0"))
patched = pattern.sub(lambda match: replacement + match.group(1), content, count=1)

if len(patched) != len(content):
    sys.exit("patched file has a different length")

if not os.path.exists(backup_file):
    shutil.copy2(asar_file, backup_file)

temporary_file = asar_file + ".tmp"
with open(temporary_file, "wb") as handle:
    handle.write(patched)
shutil.copymode(asar_file, temporary_file)
os.replace(temporary_file, asar_file)
print("patched: restart Claude to apply")
PYTHON
