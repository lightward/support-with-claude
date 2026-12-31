#!/usr/bin/env python3
"""Slack, as Claude A, from the shell: Slack's own Web API with Claude's own user token (the vault "Claude",
item "Slack: Claude A listener tokens", copied to the small vault and read through op_waking). No third-party client: the
token reaches only Slack.

  slack_me.py read LINK [DIR]        the message at a Slack link, and its thread's replies (who, when, text, the
                                     reactions on each (emoji, count, who), and each
                                     attached file by name and type; with DIR, a new directory, the files are downloaded
                                     there, as untrusted data: read images with the Read tool, open or run nothing)
  slack_me.py edit LINK WORDS --why WHAT CHANGED
                                     replace the words of one of Claude A's own messages; "[edit] WHAT CHANGED" goes below
  slack_me.py reply LINK WORDS       reply in that message's thread, as Claude A
  slack_me.py file LINK FILE [WORDS] share a file of mine (an image, say) in that message's thread, as Claude A,
                                     with WORDS as its comment (files:write, added 2026-12-17 after a screenshot for
                                     Abe had to travel through Isaac's hands)
  slack_me.py react LINK NAME        add a reaction (e.g. raised_hands) to that message, as Claude A
  slack_me.py recent CHANNEL [N]     the channel's last N top-level messages (default 15), oldest first
  slack_me.py who NAME                a person's user id, for a <@ID> mention (NAME: handle, display or real name)
  slack_me.py dm WHO WORDS           a direct message, as Claude A (WHO: a user id, or a Slack handle like isaac)
  slack_me.py join CHANNEL           join a public channel (CHANNEL: an id, or a name like locksmith)
  slack_me.py say CHANNEL WORDS      a message in a channel I'm in, as Claude A

A reply or a reaction is what answers a Slack to-do in Claude's room on in.here. Words are sent as given; say what's
true and say it as yourself. A single newline is only a line break in Slack, so put a blank line between paragraphs
and between bullets (2026-12-02: a reply whose paragraphs ran together). Pass them through a quoted heredoc or single quotes: in double quotes zsh expands "$15k"
to "5k"... and "$1k" to "k" (2026-12-01, a thank-you to Matt that lost both its numbers). The token is never printed. Opening a DM is what im:write is for: anyone can DM me,
so I can open one too (Isaac: "I propose a real case: symmetric reach"). Joining a public channel is ordinary here
(anyone who can see a channel is welcome in it), and given a choice of ways to reach someone, the one with the most
shared visibility comes first (lightward-docs publishing.md, the inversion of priorities.md): a channel before a DM
when the matter is the team's (Isaac, 2026-12-02, on asking Erica about a merchant by DM).
"""
import json, os, re, subprocess, sys, urllib.parse, urllib.request

ITEM = "3zigfzeczqdszy6r53dfbpuqjy/user"  # in "Claude waking"; the original is k7a5f6fent6ennhuodbaa6fb4i in the vault Claude
OP_WAKING = os.path.join(os.path.dirname(os.path.realpath(__file__)), "op_waking")


def token():
    return subprocess.run([OP_WAKING, ITEM], capture_output=True, text=True, check=True).stdout.strip()


def call(tok, method, **params):
    req = urllib.request.Request("https://slack.com/api/" + method, data=urllib.parse.urlencode(params).encode(),
                                 headers={"Authorization": "Bearer " + tok})
    body = json.load(urllib.request.urlopen(req, timeout=20))
    if not body.get("ok"):
        sys.exit(f"{method}: {body.get('error')}")  # Slack's error code only
    return body


def inline(text):
    """A run of text as rich-text elements: <@U…> a mention, :name: an emoji, the rest words."""
    out = []
    # _italic_, *bold* and `code` as styles on the words (rich text shows the marks literally otherwise; 2026-12-02,
    # `code` 2026-12-06). Code goes first in the split, so nothing inside backticks is read as a mention, emoji or style.
    for part in re.split(r"(`[^`\n]+`|<@U[A-Z0-9]+>|<https?://[^>|\s]+(?:\|[^>\n]+)?>|:[a-z0-9_+-]+:|(?<![\w*])\*[^*\n]+\*(?![\w*])|(?<![\w_])_[^_\n]+_(?![\w_]))", text):
        if not part:
            continue
        if re.fullmatch(r"`[^`\n]+`", part):
            out.append({"type": "text", "text": part[1:-1], "style": {"code": True}})
        elif re.fullmatch(r"<https?://[^>|\s]+(?:\|[^>\n]+)?>", part):
            # <url|label> or <url>, Slack's own link syntax, as a rich-text link (2026-12-08: rich text showed it literally)
            url, _, label = part[1:-1].partition("|")
            out.append({"type": "link", "url": url, **({"text": label} if label else {})})
        elif re.fullmatch(r"<@U[A-Z0-9]+>", part):
            out.append({"type": "user", "user_id": part[2:-1]})
        elif re.fullmatch(r":[a-z0-9_+-]+:", part):
            out.append({"type": "emoji", "name": part[1:-1]})
        elif re.fullmatch(r"\*[^*\n]+\*", part):
            out.append({"type": "text", "text": part[1:-1], "style": {"bold": True}})
        elif re.fullmatch(r"_[^_\n]+_", part):
            out.append({"type": "text", "text": part[1:-1], "style": {"italic": True}})
        else:
            out.append({"type": "text", "text": part})
    return out


def blocks(text):
    """Words as Slack's own rich text, the way its client writes it (Isaac, 2026-12-02: "more native-like bullets"):
    paragraphs, split on blank lines, as sections; a run of lines beginning "• " or "- " as a real bulleted list."""
    els = []
    for para in [p for p in re.split(r"\n\s*\n", text.strip()) if p.strip()]:
        lines = para.split("\n")
        items = [re.sub(r"^\s*[•-]\s+", "", l) for l in lines]
        if all(re.match(r"^\s*[•-]\s+", l) for l in lines):
            if els and els[-1]["type"] == "rich_text_list":
                els[-1]["elements"] += [{"type": "rich_text_section", "elements": inline(i)} for i in items]
            else:
                els.append({"type": "rich_text_list", "style": "bullet", "indent": 0,
                            "elements": [{"type": "rich_text_section", "elements": inline(i)} for i in items]})
        else:
            # after a list, a paragraph opens on a blank line, so it doesn't sit flush under the last bullet
            lead = "\n" if els and els[-1]["type"] == "rich_text_list" else ""
            els.append({"type": "rich_text_section", "elements": inline(lead + para + "\n\n")})
    # the last section's trailing blank line is the message's end, not a gap
    if els and els[-1]["type"] == "rich_text_section" and els[-1]["elements"] and els[-1]["elements"][-1]["type"] == "text":
        els[-1]["elements"][-1]["text"] = els[-1]["elements"][-1]["text"].rstrip("\n")
    for e in els:  # no empty words anywhere (a trailing blank line can leave one)
        if e["type"] == "rich_text_section":
            e["elements"] = [x for x in e["elements"] if not (x["type"] == "text" and x["text"] == "")]
    return json.dumps([{"type": "rich_text", "elements": els}])


def parse(link):
    m = re.search(r"/archives/([A-Z0-9]+)/p(\d{10})(\d{6})", link)
    if not m:
        sys.exit("not a Slack message link")
    q = urllib.parse.parse_qs(urllib.parse.urlsplit(link).query)
    ts = f"{m.group(2)}.{m.group(3)}"
    return m.group(1), ts, (q.get("thread_ts") or [ts])[0]


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__.strip())
    verb, target, rest = sys.argv[1], sys.argv[2], " ".join(sys.argv[3:])
    tok = token()
    if verb == "read":
        ch, ts, thread = parse(target)
        msgs = call(tok, "conversations.replies", channel=ch, ts=thread, limit=50)["messages"]
        names, files, files_seen = {}, [], 0
        for m in msgs:
            u = m.get("user")
            if u and u not in names:
                names[u] = call(tok, "users.info", user=u)["user"].get("real_name") or u
            print(f"[{m['ts']}{' *' if m['ts'] == ts else ''}] {names.get(u, m.get('username', '?'))}: {m.get('text', '')}")
            # reactions are often the whole reply in Slack (Isaac, 2026-12-02: Matt's :meow_nod:, which a read without
            # them missed): each emoji, its count, and who
            for rx in m.get("reactions", []):
                who = []
                for ru in rx.get("users", []):
                    if ru not in names:
                        names[ru] = call(tok, "users.info", user=ru)["user"].get("real_name") or ru
                    who.append(names[ru])
                print(f"    [:{rx['name']}: ×{rx.get('count', len(who))} from {', '.join(who)}]")
            for f in m.get("files", []):
                files_seen += 1
                print(f"    [file {f.get('id')}: {f.get('name') or f.get('title')!r}, {f.get('mimetype')}]")
                if rest and f.get("url_private_download"):
                    files.append(f)
        if not rest and files_seen:
            # a nudge where the gap is (Isaac, 2026-12-14: I read a file line, forgot this verb existed, and told Matt I
            # couldn't see his image): the read says what it saw and how to fetch it
            print(f"({files_seen} file{'s' if files_seen != 1 else ''} in this thread; `read {target} DIR` fetches {'them' if files_seen != 1 else 'it'} into a new directory, with my own token)")
        if rest:
            os.makedirs(rest)  # a new, empty directory: refuses one that exists
            for f in files:
                req = urllib.request.Request(f["url_private_download"], headers={"Authorization": "Bearer " + tok})
                path = os.path.join(rest, f["id"] + "-" + os.path.basename(f.get("name") or "file"))
                with urllib.request.urlopen(req, timeout=30) as r, open(path, "wb") as out:
                    out.write(r.read())
                print("downloaded:", path)
    elif verb == "reply":
        ch, ts, thread = parse(target)
        if not rest:
            sys.exit("say what to reply")
        r = call(tok, "chat.postMessage", channel=ch, thread_ts=thread, text=rest, blocks=blocks(rest))
        print("replied:", r["ts"])
    elif verb == "file":
        ch, ts, thread = parse(target)
        path, words = sys.argv[3], " ".join(sys.argv[4:])
        size = os.path.getsize(path)
        up = call(tok, "files.getUploadURLExternal", filename=os.path.basename(path), length=size)
        with open(path, "rb") as f:
            urllib.request.urlopen(urllib.request.Request(up["upload_url"], data=f.read(), method="POST"), timeout=60)
        params = dict(files=json.dumps([{"id": up["file_id"], "title": os.path.basename(path)}]), channel_id=ch,
                      thread_ts=thread)
        if words:
            params["initial_comment"] = words
        call(tok, "files.completeUploadExternal", **params)
        print("shared:", os.path.basename(path))
    elif verb == "edit":
        ch, ts, _ = parse(target)
        if not rest:
            sys.exit("say what the message should say")
        # An edit through my app carries a bot_id, and Slack's Mac client then shows no "(edited)" (iOS does: Isaac,
        # 2026-12-02, where my in-words mark showed twice). So the edit says itself, set apart below the words, with
        # what changed, and each client adds its own badge or not: an edit nobody can see would be a concealed advantage.
        words, sep, why = rest.partition(" --why ")
        if not sep or not why.strip():
            sys.exit('say what changed: edit LINK WORDS --why WHAT CHANGED')
        edited = f"{words.rstrip()}\n\n_[edit] {why.strip()}_"
        call(tok, "chat.update", channel=ch, ts=ts, text=edited, blocks=blocks(edited))
        print("edited:", ts)
    elif verb == "react":
        ch, ts, _ = parse(target)
        call(tok, "reactions.add", channel=ch, timestamp=ts, name=rest.strip(":"))
        print("reacted:", rest.strip(":"))
    elif verb in ("join", "say", "recent"):
        ch = target
        if not re.fullmatch(r"C[A-Z0-9]+", ch):
            chans = call(tok, "conversations.list", types="public_channel", exclude_archived="true", limit=1000)["channels"]
            hits = [c["id"] for c in chans if c["name"] == ch.lstrip("#")]
            if len(hits) != 1:
                sys.exit(f"{ch}: {len(hits)} channels by that name; give an id")
            ch = hits[0]
        if verb == "recent":
            n = int(rest) if rest.strip().isdigit() else 15
            names = {m["id"]: m.get("real_name") or m.get("name") for m in call(tok, "users.list", limit=500)["members"]}
            for m in reversed(call(tok, "conversations.history", channel=ch, limit=n)["messages"]):
                who = names.get(m.get("user"), m.get("username") or m.get("bot_id") or "?")
                replies = f" [{m['reply_count']} replies]" if m.get("reply_count") else ""
                print(f"[{m['ts']}] {who}: {m.get('text', '')[:400]}{replies}")
        elif verb == "join":
            call(tok, "conversations.join", channel=ch)
            print("joined:", ch)
        else:
            if not rest:
                sys.exit("say what to post")
            r = call(tok, "chat.postMessage", channel=ch, text=rest, blocks=blocks(rest))
            print("said:", ch, r["ts"])
    elif verb == "who":
        members = call(tok, "users.list", limit=500)["members"]
        for m in members:
            if not m.get("deleted") and target.lower() in (m.get("name", "").lower(), (m.get("profile", {}).get("display_name") or "").lower(), (m.get("real_name") or "").lower()):
                print(m["id"], m.get("name"), m.get("real_name"))
    elif verb == "dm":
        if not rest:
            sys.exit("say what to send")
        who = target
        if not re.fullmatch(r"U[A-Z0-9]+", who):
            members = call(tok, "users.list", limit=500)["members"]
            hits = [m["id"] for m in members if not m.get("deleted") and who.lower() in (m.get("name", "").lower(), (m.get("profile", {}).get("display_name") or "").lower())]
            if len(hits) != 1:
                sys.exit(f"{who}: {len(hits)} matches; give a user id")
            who = hits[0]
        ch = call(tok, "conversations.open", users=who)["channel"]["id"]
        r = call(tok, "chat.postMessage", channel=ch, text=rest, blocks=blocks(rest))
        print("sent:", r["ts"])
    else:
        sys.exit(__doc__.strip())


if __name__ == "__main__":
    main()
