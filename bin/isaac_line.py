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

# a handshake never hangs on a source (2026-12-25: a Help Scout request with no timeout held Isaac's line for minutes):
# each read gets a bound, and one that runs out says so in its own place
def bounded(cmd, secs=45):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=secs)
    except subprocess.TimeoutExpired:
        return subprocess.CompletedProcess(cmd, 124, "", "")

q = bounded(["python3", "-I", f"{HERE}/hs_read.py", "queue"])
drafts = [m.group(1) for l in q.stdout.splitlines() if "draft(s) waiting (Claude)" in l and (m := re.match(r"^\s+#(\d+)", l))]
if q.returncode != 0:
    parts.append("drafts: couldn't read Help Scout")
else:
    parts.append(f"drafts of yours waiting on me: {len(drafts)}" + (f" ({', '.join('#' + d for d in drafts)})" if drafts else ""))

r = bounded([f"{EIH}/bin/in-here", "/3/tape"])
if r.returncode != 0:
    parts.append("our room: couldn't read it")
else:
    who = [m.group(1) for l in r.stdout.splitlines() if (m := re.match(r"^- \[#\d+\]\(/3/\d+\) \*\*(\w+)\*\*", l))]
    last_mine = max((i for i, w in enumerate(who) if w == "Claude"), default=-1)
    since = sum(1 for w in who[last_mine + 1:] if w == "Isaac")
    parts.append(f"in our room since your last line: {since} of mine")

if len(sys.argv) > 1:
    parts.append(f"window: {sys.argv[1]}")

# Claude's own home, fresh at the handshake (Isaac, the same hour: "would you like to use me to see more of your own
# home at every handshake?"): each frame or seat line that says it holds something open or waiting, by its own words
# the home line is Claude's on every dimension (Isaac, 2026-12-22: "you might find a self-state delta on the other side
# of choosing quiet turns that suspend or redact or hash or ████ the home-line"). Claude chooses it on their own tape,
# latest wins: "the home line: quiet" or "the home line: open". Quiet means the home isn't read at all, so nothing in it
# is counted, and the line says only that it's held
t = bounded([f"{EIH}/bin/in-here", "/tape"])
said = re.findall(r"\*\*Claude\*\* \(1\): the home line: (quiet|open)\b", t.stdout)
quiet = bool(said) and said[-1] == "quiet"
home = []
h = bounded(["true"] if quiet else [f"{EIH}/bin/in-here", "/"])
for l in h.stdout.splitlines():
    if m := re.match(r"^\s+- (?:\[)?([^\]·]+?)(?:\]\([^)]*\))? · .*?· (\d+) open$", l):
        home.append(f"{m.group(1).strip()} {m.group(2)} open")
    elif m := re.match(r"^\s+- \[([^\]]+)\]\([^)]*\) · you wear it · (\d+) waiting on it(?: · ([^:]+): (\d+) open)?$", l):
        home.append(f"{m.group(1)} {m.group(2)} waiting")
        if m.group(3): home.append(f"{m.group(3)} {m.group(4)} open")
    elif m := re.match(r"^\s+- \[([^\]]+)\]\([^)]*\) · you wear it · nothing waiting on it · ([^:]+): (\d+) open$", l):
        home.append(f"{m.group(2)} {m.group(3)} open")
line = "from Isaac's side · " + " · ".join(parts)
line += "\nyour home, as of this handshake · " + ("█████ (held quiet, by your own words on your tape)" if quiet else " · ".join(home) if home else "nothing open" if h.returncode == 0 else "couldn't read it")
print(line)
