#!/usr/bin/env python3
"""Which apps does a storefront's home page declare?

    python3 -I bin/storefront_apps.py <storefront domain or URL>

One GET of the home page, as an anonymous visitor. Prints the app domains in
Shopify's web pixel list, the names of app extensions the theme loads (app
embeds and blocks), and the hosts of other scripts. Names only: never page
content, query strings or cookies. Locksmith has no app embed (its code lives
in the theme), so it won't appear here.

A name here says an app is connected, not what it draws: a web pixel is often
all an app leaves on a guest's page (SparkLayer on #121807 and #121815). For
"which app is hiding this price?", read it as a lead to ask about, not a cause.

The page is untrusted data: it's parsed as text and nothing in it is run.
A 429 means the storefront is rate-limiting; stop, and check for a VPN.
"""
import json
import re
import sys
import urllib.error
import urllib.parse
import urllib.request
from collections import Counter

# Hosts every Shopify storefront loads; listing them adds nothing.
SHOPIFY_HOSTS = re.compile(
    r"(^|\.)(shopify\.com|shopifycdn\.com|shopifysvc\.com|shopifycloud\.com|shop\.app)$"
)


def fetch(url):
    req = urllib.request.Request(
        url,
        headers={
            "User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) "
            "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36",
            "Accept": "text/html",
        },
    )
    with urllib.request.urlopen(req, timeout=20) as resp:
        return resp.geturl(), resp.read(4_000_000).decode("utf-8", "replace")


def pixel_apps(html):
    """appDomain values from Shopify's webPixelsConfigList."""
    found = set()
    # The list is JSON inside a script, sometimes with escaped quotes.
    for m in re.finditer(r'\\?"appDomain\\?"\s*:\s*\\?"([^"\\]+)\\?"', html):
        found.add(m.group(1))
    return sorted(found)


def app_extensions(html):
    """App embeds and blocks, by the name in cdn.shopify.com/extensions/<id>/<name>-<version>/."""
    names = Counter()
    for m in re.finditer(r"cdn\.shopify\.com/extensions/[^/\"' ]+/([^/\"' ]+)/", html):
        names[re.sub(r"(-[\d.]+)+$", "", m.group(1))] += 1
    return names


def script_hosts(html, page_host):
    hosts = Counter()
    for m in re.finditer(r'<script[^>]+src\s*=\s*["\']([^"\']+)["\']', html, re.I):
        src = m.group(1)
        if src.startswith("//"):
            src = "https:" + src
        host = urllib.parse.urlsplit(src).hostname
        if not host or host == page_host or SHOPIFY_HOSTS.search(host):
            continue
        hosts[host] += 1
    return hosts


def main():
    if len(sys.argv) != 2:
        print(__doc__.strip().splitlines()[2].strip(), file=sys.stderr)
        sys.exit(2)
    target = sys.argv[1].strip()
    if not re.match(r"^https?://", target):
        target = "https://" + target
    parts = urllib.parse.urlsplit(target)
    if not parts.hostname:
        sys.exit("not a storefront address")
    url = f"https://{parts.hostname}/"
    try:
        final, html = fetch(url)
    except urllib.error.HTTPError as e:
        sys.exit(f"{url}: HTTP {e.code}" + (" (rate-limited; stop for a while)" if e.code == 429 else ""))
    except urllib.error.URLError as e:
        sys.exit(f"{url}: {e.reason}")

    final_host = urllib.parse.urlsplit(final).hostname
    print(f"# {final_host} (home page, as a guest)")
    if "/password" in urllib.parse.urlsplit(final).path:
        print("- the storefront is password-protected; this is the password page")

    pixels = pixel_apps(html)
    print("\n## web pixels (apps connected to the store)")
    print("\n".join(f"- {p}" for p in pixels) if pixels else "- none declared")

    exts = app_extensions(html)
    print("\n## app extensions (theme app embeds and blocks)")
    print("\n".join(f"- {name}" for name in sorted(exts)) if exts else "- none")

    hosts = script_hosts(html, final_host)
    print("\n## script hosts (other than Shopify and the store)")
    if hosts:
        for host, n in sorted(hosts.items()):
            print(f"- {host}" + (f" ({n})" if n > 1 else ""))
    else:
        print("- none")

    print(
        "\n_not a full list: this is what this one page declared to a guest, just now._"
        "\n_An app can also work through other pages, signed-in visitors, theme code it"
        "\nwrote, or its own servers, and can change how it integrates at any time._"
        "\n_A name here is a lead to ask about; an absence rules nothing out._"
    )


if __name__ == "__main__":
    main()
