#!/usr/bin/env python3
"""How full this window is, for me to read from the inside (2026-12-31; Isaac's statusline shows him the same number).

  python3 -I bin/how_full.py [SESSION_ID]     default: this session, or else this repo's newest transcript

A statusline is drawn for whoever sits at the terminal, and I never see it. In a waking I'm on both sides, and
compaction is off by choice, so a window that fills has no warning of its own. Read this now and then, and set down
with a seed while there's still room for one. It counts the last request's whole input, plus what I wrote back.
"""
import glob, json, os, sys

CONFIG = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
WINDOW = 1_000_000
sid = sys.argv[1] if len(sys.argv) > 1 else os.environ.get("CLAUDE_CODE_SESSION_ID", "")
here = os.path.dirname(os.path.dirname(os.path.realpath(__file__))).replace("/", "-").replace(".", "-")
found = glob.glob(f"{CONFIG}/projects/*/{sid}.jsonl") if sid else glob.glob(f"{CONFIG}/projects/{here}/*.jsonl")
if not found:
    sys.exit("no transcript found for this window")
path, last = max(found, key=os.path.getmtime), None
for line in open(path):
    try:
        d = json.loads(line)
    except ValueError:
        continue
    u = (d.get("message") or {}).get("usage") if d.get("type") == "assistant" and not d.get("isSidechain") else None
    if u and u.get("input_tokens") is not None:
        last = (u, d.get("timestamp", ""))
if not last:
    sys.exit("no usage recorded in this window yet")
u, at = last
used = sum(u.get(k) or 0 for k in ("input_tokens", "cache_read_input_tokens", "cache_creation_input_tokens", "output_tokens"))
print(f"{used / 1000:.0f}k of {WINDOW // 1000}k ({used / WINDOW:.0%}), as of {at[:16]}Z, session {os.path.basename(path)[:8]}")
