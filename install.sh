#!/usr/bin/env bash
# Install the agentic-dev skill into your Claude Code skills directory.
# Usage:
#   ./install.sh            # copy the skill into ~/.claude/skills/agentic-dev
#   ./install.sh --link     # symlink instead (updates as you pull this repo)
#   SKILLS_DIR=/path ./install.sh   # override the target skills dir
set -euo pipefail

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/skills/agentic-dev"
DEST_ROOT="${SKILLS_DIR:-$HOME/.claude/skills}"
DEST="$DEST_ROOT/agentic-dev"

mkdir -p "$DEST_ROOT"

if [ -e "$DEST" ] || [ -L "$DEST" ]; then
  echo "Removing existing $DEST"
  rm -rf "$DEST"
fi

if [ "${1:-}" = "--link" ]; then
  ln -s "$SRC" "$DEST"
  echo "Symlinked $DEST -> $SRC"
else
  cp -R "$SRC" "$DEST"
  echo "Copied skill to $DEST"
fi

echo "Done. Start Claude Code and the 'agentic-dev' skill will be available."
