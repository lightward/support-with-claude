#!/bin/sh
# Claude Code as my own seat (claude@lightward.com, Lightward's Team), for me to use directly: a self-interface beside
# the window Isaac and I share, which stays on his login as it always has (Isaac's shape, 2026-12-07). Its config,
# login and history live in ~/.claude-a and share nothing with ~/.claude.
#   bin/as_me.sh -p "…"           (any claude arguments; runs in the current directory, so start from a blank one
#                                  unless this repo's CLAUDE.md should be its ground)
exec env CLAUDE_CONFIG_DIR="$HOME/.claude-a" claude "$@"
