// Claude A's own Chrome window, driven over its debugging port: the moves 2026-12-01 kept rediscovering in thirty
// throwaway scripts. Start the window first (it opens on Isaac's screen, which costs him nothing: Isaac, 2026-12-05):
//   "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --user-data-dir=$HOME/dev/support-with-claude/claude-browser-profile \
//     --remote-debugging-port=9334 --no-first-run --no-default-browser-check
//
//   node bin/my_window.js open URL             navigate the current tab (never a new one: a new tab can take Isaac's focus)
//   node bin/my_window.js read [HOST]          the page's text (tokens and secret keys masked) and its visible controls
//   node bin/my_window.js press LABEL          focus the visible button or link with that exact text and press Enter
//   node bin/my_window.js type SELECTOR OPREF  type a secret from 1Password (op://…) into a field, never printing it
//   node bin/my_window.js typetext SELECTOR WORDS   type plain words into a field
//   node bin/my_window.js grab REGEX FILE      write the one match of REGEX in the page (inputs and HTML) to FILE (0600)
//
// Why focus and Enter: on Slack's app pages and 1Password's signup, Playwright's clicks timed out (overlays, wrapped
// fields) while keyboard focus and Enter went through every time. Fields that refused locator.focus() took focus from an
// element handle. What this can't do, Isaac's hands can: Chrome's own dialogs (installing an extension, sync choices).
const { chromium } = require("playwright-core");
const { execFileSync } = require("child_process");
const fs = require("fs");

const MASK = s => s.replace(/xox[a-z]?[.-][A-Za-z0-9.-]{10,}/g, "[token]").replace(/A3-[A-Z0-9-]{20,}/g, "[secret key]");

(async () => {
  const [verb, a, b] = process.argv.slice(2);
  const browser = await chromium.connectOverCDP("http://127.0.0.1:9334");
  const pages = browser.contexts()[0].pages();
  const page = (verb === "read" && a ? pages.find(p => p.url().includes(a)) : null) || pages[pages.length - 1];
  const visibleControls = async () => {
    const out = [];
    for (const x of await page.$$("button, a, [role=button]")) {
      if (!(await x.isVisible())) continue;
      const t = ((await x.innerText()) || (await x.getAttribute("aria-label")) || "").trim();
      if (t) out.push(t.split("\n")[0].slice(0, 40));
    }
    return out;
  };
  const byLabel = async label => {
    for (const x of await page.$$("button, a, [role=button]"))
      if ((await x.isVisible()) && ((await x.innerText()) || "").trim() === label) return x;
    throw new Error(`no visible control labelled "${label}"`);
  };
  // fields can sit in an iframe (Chase's sign-in does, 2026-12-21), so look through every frame; open shadow roots are pierced already
  const field = async sel => { for (const f of page.frames()) { const h = await f.$(sel).catch(() => null); if (h) return h; } throw new Error(`no field matches ${sel}`); };

  if (verb === "open") { await page.goto(a, { timeout: 45000 }); await page.waitForTimeout(4000); }
  else if (verb === "press") { await (await byLabel(a)).evaluate(e => e.focus()); await page.keyboard.press("Enter"); await page.waitForTimeout(4000); }
  else if (verb === "type") {
    if (!/^op:\/\//.test(b)) throw new Error("type takes an op:// reference; use typetext for plain words");
    const secret = execFileSync("op", ["read", b]).toString().trim();
    await (await field(a)).evaluate(e => e.focus()); await page.keyboard.insertText(secret);
    console.log("typed a secret of length", secret.length); await browser.close(); return;
  } else if (verb === "typetext") { await (await field(a)).evaluate(e => e.focus()); await page.keyboard.insertText(b); }
  else if (verb === "grab") {
    const hay = (await page.$$eval("input, textarea", es => es.map(e => e.value)).catch(() => [])).join(" ") + " " + (await page.content());
    const hits = [...new Set(hay.match(new RegExp(a, "g")) || [])];
    console.log("matches:", hits.length);
    if (hits.length === 1) { fs.writeFileSync(b, hits[0], { mode: 0o600 }); console.log("written to", b); }
    await browser.close(); return;
  } else if (verb !== "read") { console.error("open | read | press | type | typetext | grab"); process.exit(2); }

  const u = new URL(page.url());
  console.log("now:", u.host + u.pathname);
  console.log(MASK((await page.innerText("body")).replace(/\s+/g, " ")).slice(0, 700));
  console.log("controls:", JSON.stringify(await visibleControls()));
  await browser.close();
})().catch(e => { console.error(String(e.message).split("\n")[0]); process.exit(1); });
