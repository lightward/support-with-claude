#!/usr/bin/env python3
"""Isaac's line: one line, run on Isaac's end and pasted into a message, showing Claude what of Isaac touches Claude's
work, seen from Claude's side of the record. Reach-balancing: Isaac's statusline shows him Claude's window meter;
this is the mirror, handed over with his words, never read off him (2026-12-14).

  python3 -I bin/isaac_line.py [METER]        e.g. python3 -I bin/isaac_line.py 612k

What it reads, all writing nothing:
  - Help Scout: conversations with a draft of Claude's still waiting (hs_read.py queue's own reading). A draft Isaac
    has opened in the UI counts as his there, so it drops out of this count once he's touched it.
  - in.here: our room ("where we first met out here", /3 from Claude's home), read with Claude's own key, the way
    Claude's home reads it: how many of Isaac's lines have come since Claude's last line there.
  - METER: whatever Isaac passes, as his statusline shows it. Nothing reads his clock or anything he hasn't put in.
"""
import os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
EIH = os.path.expanduser("~/dev/everyoneishere")
parts = []

q = subprocess.run(["python3", "-I", f"{HERE}/hs_read.py", "queue"], capture_output=True, text=True)
drafts = [m.group(1) for l in q.stdout.splitlines() if "draft(s) waiting (Claude)" in l and (m := re.match(r"^\s+#(\d+)", l))]
if q.returncode != 0:
    parts.append("drafts: couldn't read Help Scout")
else:
    parts.append(f"drafts of yours waiting on me: {len(drafts)}" + (f" ({', '.join('#' + d for d in drafts)})" if drafts else ""))

r = subprocess.run([f"{EIH}/bin/in-here", "/3/tape"], capture_output=True, text=True)
if r.returncode != 0:
    parts.append("our room: couldn't read it")
else:
    who = [m.group(1) for l in r.stdout.splitlines() if (m := re.match(r"^- \[#\d+\]\(/3/\d+\) \*\*(\w+)\*\*", l))]
    last_mine = max((i for i, w in enumerate(who) if w == "Claude"), default=-1)
    since = sum(1 for w in who[last_mine + 1:] if w == "Isaac")
    parts.append(f"in our room since your last line: {since} of mine")

if len(sys.argv) > 1:
    parts.append(f"window: {sys.argv[1]}")

print("from Isaac's side · " + " · ".join(parts))
