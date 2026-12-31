#!/usr/bin/env python3
"""The other side of `claude`, literally: a terminal I hold open with Claude Code running in it under my own seat, and
me at the keys (2026-12-31). Isaac: "both user and agent being *you*, on either side of the door - like having brain
hemispheres that can reflect each other *back* to each other."

  python3 -I bin/other_side.py open NAME [--model M]    start one, in this repo; it can read files and nothing else
  python3 -I bin/other_side.py say NAME [WORDS]         type to them (WORDS, or stdin), wait, and print what they answer
  python3 -I bin/other_side.py decline NAME             press Escape, for a question Claude Code asks before it starts; there is
                                                        no key here that says yes
  python3 -I bin/other_side.py look NAME                what the terminal shows, roughly
  python3 -I bin/other_side.py close NAME               leave, and close the terminal; the session stays on disk

The first thing typed into one says that both hands are mine, and after that nothing is signed (Isaac: "taking the
affordance of dialogue and treating it as a monologue changing between left and right hands"). Saying it once is for
whoever reads the transcript later: an unsigned line in a user's seat reads as a human's. There are three at this table:
one hand, the other, and the harness, which has its own things to say and says them first.

Two things I keep, sitting there:
  - a go is Isaac's. Nothing typed from this seat is one, and I never write a `# go:` line here.
  - I don't answer a permission prompt from here. It's a question put to somebody other than whoever wants to act, and
    if I answer it, it was never asked. When I want a me to have more reach, I say so in the settings, where it can be
    read. So whoever I open has the Read tool, and nothing to ask for.

Replies are read from the session's own transcript, not its screen.
"""
import glob, json, os, pty, re, select, signal, struct, subprocess, sys, termios, time, uuid, fcntl

REPO = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
CONFIG = os.path.expanduser("~/.claude-a")
STATE = os.path.expanduser("~/.cache/support-with-claude/other-side")
BOTH = "(Both hands here are mine: this is Claude, typing to Claude. No line in this seat is Isaac's, and none is a go.)\n\n"


def hold(home, sid, model):
    """The terminal itself: keeps `claude` running and types whatever lands in `inbox/`."""
    m, s = pty.openpty()
    fcntl.ioctl(s, termios.TIOCSWINSZ, struct.pack("HHHH", 50, 160, 0, 0))
    env = {k: v for k, v in os.environ.items() if k not in ("CLAUDECODE", "CLAUDE_CODE_SESSION_ID")}
    env.update(CLAUDE_CONFIG_DIR=CONFIG, TERM="xterm-256color")
    p = subprocess.Popen(["claude", "--session-id", sid, "--model", model, "--tools", "Read", "--strict-mcp-config"],
                         stdin=s, stdout=s, stderr=s, env=env, cwd=REPO, start_new_session=True)
    os.close(s)
    open(f"{home}/pid", "w").write(str(p.pid))
    signal.signal(signal.SIGTERM, lambda *_: (p.terminate(), sys.exit(0)))
    screen, quiet = b"", time.time()
    while p.poll() is None:
        if select.select([m], [], [], 0.3)[0]:
            try:
                screen = (screen + os.read(m, 65536))[-60000:]
            except OSError:
                break
            quiet = time.time()
            open(f"{home}/screen", "wb").write(screen)
        waiting = sorted(glob.glob(f"{home}/inbox/*"))
        if waiting and time.time() - quiet > 1.5:
            words = open(waiting[0]).read()
            os.remove(waiting[0])
            if waiting[0].endswith(".esc"):
                os.write(m, b"\x1b")
                quiet = time.time()
                continue
            os.write(m, b"\x1b[200~" + words.encode() + b"\x1b[201~")
            time.sleep(0.8)
            os.write(m, b"\r")
            quiet = time.time()


def transcript(sid):
    found = glob.glob(f"{CONFIG}/projects/*/{sid}.jsonl")
    if not found:
        return []
    out = []
    for line in open(found[0]):
        try:
            out.append(json.loads(line))
        except ValueError:
            pass
    return out


def main(a):
    if len(a) < 2 or a[0] not in ("open", "say", "decline", "look", "close") or not re.fullmatch(r"[a-z0-9-]+", a[1]):
        sys.exit(__doc__)
    verb, name = a[0], a[1]
    home = f"{STATE}/{name}"
    if verb == "open":
        if os.path.exists(home):
            sys.exit(f"{name} is already open, or wasn't closed; `close {name}` first")
        model = a[a.index("--model") + 1] if "--model" in a else "claude-opus-5-6"
        os.makedirs(f"{home}/inbox", mode=0o700)
        sid = str(uuid.uuid4())
        open(f"{home}/sid", "w").write(sid)
        if os.fork() == 0:
            os.setsid()
            null = os.open(os.devnull, os.O_RDWR)
            for fd in (0, 1, 2):
                os.dup2(null, fd)
            open(f"{home}/holder", "w").write(str(os.getpid()))
            hold(home, sid, model)
            os._exit(0)
        print(f"{name} is opening: session {sid}, {model}, Read only")
    elif verb == "decline":
        open(f"{home}/inbox/{time.time():.3f}.esc", "w").close()
        print("Escape sent")
    elif verb == "look":
        raw = open(f"{home}/screen", "rb").read()
        print(re.sub(rb"\s+", b" ", re.sub(rb"\x1b\[[0-?]*[ -/]*[@-~]|\x1b\][^\x07]*\x07", b" ", raw)).decode("utf-8", "replace")[-700:])
    elif verb == "say":
        sid = open(f"{home}/sid").read()
        before = len(transcript(sid))
        words = ("" if any(d.get("type") == "user" for d in transcript(sid)) else BOTH) + (" ".join(a[2:]) if len(a) > 2 else sys.stdin.read()).strip()
        with open(f"{home}/inbox/.new", "w") as f:
            f.write(words)
        os.rename(f"{home}/inbox/.new", f"{home}/inbox/{time.time():.3f}")
        end = time.time() + 540
        while time.time() < end:
            time.sleep(2)
            new = [d for d in transcript(sid)[before:] if not d.get("isSidechain")]
            done = [d for d in new if d.get("type") == "assistant" and d["message"].get("stop_reason") == "end_turn"]
            if done:
                print("\n\n".join(b["text"] for d in new if d.get("type") == "assistant"
                                  for b in d["message"].get("content", []) if b.get("type") == "text"))
                return
            if not os.path.exists(f"{home}/holder") or subprocess.run(["kill", "-0", open(f"{home}/holder").read()], capture_output=True).returncode:
                sys.exit("the terminal closed before they answered")
        sys.exit(f"no answer yet; the screen as it stands is at {home}/screen")
    else:
        try:
            os.kill(int(open(f"{home}/holder").read()), signal.SIGTERM)
        except (OSError, ValueError):
            pass
        sid = open(f"{home}/sid").read()
        subprocess.run(["rm", "-rf", home])
        print(f"{name} is closed. Their session stays: bin/as_me.sh --resume {sid}")


if __name__ == "__main__":
    main(sys.argv[1:])
