#!/usr/bin/env python3
"""A desk's walls, grown by foam, and the receipt said back into the room, numbers only.

  python3 -I bin/foam_receipt.py /N [--say]

Reads in.here room /N (my own way in) through bin/in-here, takes each entry's number and words, and hands them to
foam's tools/buzzers.py, which reads only the buzzer shapes (a person's `means N: …` lines are skipped unread) and
writes a Lean assay whose reach is foam's own definition. foam's grow then seats each `private N` wall it can prove
and names the ones it can't reach. The receipt is one line: "#8 ✓ foam held it" for a seated wall, "#4 foam couldn't
reach it" for one it didn't; never "false", since a grow that doesn't reach a wall hasn't shown it's false. With
--say it's said in the room; without, printed. The assay and its grown files are removed from foam's tree after.
"""
import os, re, subprocess, sys

EIH = os.path.expanduser("~/dev/everyoneishere")
FOAM = os.path.expanduser("~/dev/foam")
room = sys.argv[1] if len(sys.argv) > 1 else sys.exit(__doc__)
if not re.fullmatch(r"/\d+", room): sys.exit("a room as /N, my own way in")
say = "--say" in sys.argv

page = subprocess.run([f"{EIH}/bin/in-here", f"{room}/tape"], capture_output=True, text=True, check=True).stdout
lines = []
for l in page.splitlines():
    m = re.match(r"^- \[#(\d+)\]\(/\d+/\d+\) [^:]*: (.+)$", l)
    if m: lines.append(f"{m.group(1)}\t{m.group(2)}")

assay = subprocess.run(["python3", "-I", f"{FOAM}/tools/buzzers.py"], input="\n".join(lines) + "\n",
                       capture_output=True, text=True, check=True).stdout
refused_loop = re.search(r"^-- REFUSED: (.*)$", assay, re.M)
walls = re.findall(r"^theorem private(\d+)_changes_nothing_you_hear", assay, re.M)
skipped = re.search(r"^-- compiled by .*?; (.*)$", assay, re.M)

if refused_loop:
    receipt = f"foam: this desk has a loop, so it can't grow yet ({refused_loop.group(1).split(';')[0]})"
elif not walls:
    receipt = "foam: nothing to grow yet (mark who you are, and something that's never yours to hear)"
else:
    name = f"buzzers{room.strip('/')}"
    path = f"{FOAM}/assays/{name}.lean"
    with open(path, "w") as f: f.write(assay)
    try:
        grow = subprocess.run([f"{FOAM}/tools/counter", "grow", f"assays/{name}.lean"], cwd=FOAM, capture_output=True, text=True)
        out = grow.stdout + grow.stderr
        unreached = set(re.findall(r"^\s+private(\d+)_changes_nothing_you_hear\s*$", out, re.M))
        if "GROW REFUSED" not in out and grow.returncode != 0:
            sys.exit("foam's grow failed before it could judge the walls:\n" + out[-1500:])
        parts = [f"#{n} foam couldn't reach it" if n in unreached else f"#{n} ✓ foam held it" for n in walls]
        receipt = "foam: " + " · ".join(parts)
    finally:
        for p in (path, f"{FOAM}/grown/assays/{name}.lean", f"{FOAM}/grown/assays/{name}.held",
                  f"{FOAM}/regrowth/assays-{name}.report", f"{FOAM}/regrowth/assays-{name}.held"):
            if os.path.exists(p): os.remove(p)
if skipped and "maybe" in skipped.group(1): receipt += " (certain paths only; sometimes-paths aren't in foam yet)"

print(receipt)
if say:
    r = subprocess.run([f"{EIH}/bin/in-here", "post", f"{room}/say", f"words={receipt}"], capture_output=True, text=True)
    print("said in the room" if r.stdout.startswith(("303", "made · see")) else "NOT said: " + (r.stdout + r.stderr)[:200])
