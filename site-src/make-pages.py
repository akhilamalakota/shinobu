#!/usr/bin/env python3
"""Writes the pages of darkproof.app into ../site, so that every page has the same menu, the same footer and the
same set of styles. Run it from the repository root after changing the shell below, a file in site-src/content/,
PRIVACY.md or TERMS.md:

    python3 site-src/make-pages.py

This file and content/ live in site-src/, beside site/, on purpose: the deploy routine packs only site/, so the
tools and the page sources can never be uploaded by mistake.

What it writes:
  download.html, travels.html, questions.html, join.html, 404.html, outages.html, darkroom.html, coin.html, review.html
      the shell below around the page's own part, which is the file of the same name in content/
  roadmap.html
      the same, and its eras with their numbers, from the list ROADMAP_ERAS below
  privacy.html, terms.html
      the shell around the text of PRIVACY.md and TERMS.md, word for word (the same Markdown rules as the old
      site/make-privacy.py: # and ## headings, paragraphs, "- " lists with one level of nesting, **bold**, `code`,
      https addresses and the support e-mail address, which become links)
  index.html
      only its menu and footer, between the "shell:menu" and "shell:footer" marks; the rest of the home page is
      written by hand

Each page keeps its own Content-Security-Policy: the lines below are the ones the old pages had.
"""
import html
import pathlib
import re

HERE = pathlib.Path(__file__).resolve().parent
REPO = HERE.parent          # PRIVACY.md and TERMS.md are in the repository's root
SITE = REPO / "site"        # what gets served and uploaded

CSP_STATIC = "default-src 'none'; style-src 'self'; img-src 'self'; font-src 'self'; base-uri 'none'; form-action 'none'"
CSP_SCRIPT = "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'none'; base-uri 'none'; form-action 'none'"
CSP_OUTAGES = "default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'"
CSP_HOLDER = CSP_OUTAGES   # the coin page and the download page: their scripts may reach this site (holder.php, test-build.php) and nothing else
CSP_DARKROOM = "default-src 'none'; script-src 'self' 'wasm-unsafe-eval'; worker-src 'self' blob:; style-src 'self'; img-src 'self'; font-src 'self'; connect-src 'self' https://huggingface.co https://*.hf.co; base-uri 'none'; form-action 'none'"

# One line of version for the shared styles and scripts: raise it when one of them changes, so no browser keeps an
# old copy beside a new page.
V = "19"

# Where the app's code is public.
CODE = "https://gitlab.com/darkproof-group/darkproof"

# ---- The roadmap page -----------------------------------------------------------------------------------------------
# Era 6 ("Its own economy") is about money: the coin moving with no internet, and people being paid for running a
# box. The owner decided on 2026-11-24 to show it: marked "Being explored", with a line that says it is an idea and
# not an offer. False takes it off the page again, and the eras after it move up one number.
ROADMAP_ERA6 = True

# Each era: its name, its one sentence (or None), where it stands, its lines, a short name for it (used only to
# tell Era 6 apart), and a small note under it (or None; several notes as a tuple). The words were approved by the owner on 2026-11-24. An era says "Next" or
# "Later"; "Being built" belongs only to work that has really started, and that is listed in content/roadmap.html.
# No company or person is named that the project has no agreement with: no satellite operator, no space agency, no
# phone maker.
ROADMAP_ERAS = (
    ("One app, every mesh", "DarkProof talks to the other off grid networks, not only its own.", "Next",
     # "A shared public chat with bitchat" was this era's first line. Work on it started on 2026-11-25, so on the
     # owner's word ("Yes, move it") it stands under "Being built" in content/roadmap.html. It comes back here, or
     # goes to "Live now", only when that is true: it is in no build, and the page must not suggest that it works.
     # The last two lines and the second note were added on the owner's wish of 2026-11-25 ("Add it in era one"):
     # payments are an idea, nothing of them is in any app, and DarkProof has no wallet. What the note says a Ring
     # hides is what Helius's own description of its standard Ring says; change it when that changes.
     ("Meshtastic and MeshCore radios beside it", "One app that reaches every off grid network",
      "Optional Solana payments beside the chat, through Helius's Solana Privacy Rings",
      "Messaging stays separate: no wallet needed to talk"),
     "mesh", ("bitchat, Meshtastic and MeshCore are other people's projects. DarkProof is separate from them.",
              "Solana Privacy Rings is Helius's project, and nothing is agreed with them. Payments are an idea, not an "
              "offer: nothing is built, and DarkProof has no wallet. Today a Ring hides amounts and assets. Wallet "
              "addresses stay visible.")),
    ("A network nobody owns", "Rooftops carry the network, so it works even when few phones are near.", "Later",
     ("A small solar box that covers a neighbourhood", "Ten cities, then a hundred, on a live map", "Holders adopt a box and name it"),
     "roofs", None),
    ("One bar is enough", "One connection, shared with everyone around it.", "Later",
     ("One phone with a satellite connection lights up the street", "Boxes on buses, taxis and delivery bikes carry messages across a city"),
     "bar", None),
    ("Above the clouds", "A country goes dark. Its check-ins still get out.", "Later",
     ("A small satellite that picks up messages and drops them where there is internet",),
     "orbit", None),
    ("The off grid internet", "More than messages.", "Later",
     ("News, maps and small apps that travel phone to phone", "A kit for other developers, so any app keeps working with no internet"),
     "apps", None),
    ("Its own economy", None, "Being explored",
     ("The coin moves with no internet, carried by the mesh", "People who run rooftop boxes are paid by the network"),
     "coin", "None of this exists. It is an idea, not an offer."),
    ("The default", None, "Later",
     ("“I need help” reaches emergency services straight from the mesh", "Phones that ship with it switched on",
      "And the far end of the same idea: a network with no towers that tolerates delay is the kind being planned for Mars"),
     "mars", None),
)


# Eras the owner will write later, one at a time (their wish of 2026-11-24: "some secret eras where i can put later
# more ideas so people will think what else we will have"). They hold nothing yet, and the page says only that:
# "Still being written." It must never say or hint that something already decided is being kept back. Each entry
# here is one closed era: the lengths of the blacked-out words that stand where its name will be. They are numbered
# after the last era above. To open one: write its era into ROADMAP_ERAS and take the first entry out of this list.
ROADMAP_LOCKED = ((6, 4), (4, 7), (7,))


def roadmap_parts():
    """The roadmap page's eras, numbered as they are shown, and the eras not written yet. Each era is an ordinary
    section of the site: a label, a title, a sentence, a list. Nothing here has a look of its own."""
    eras = [e for e in ROADMAP_ERAS if ROADMAP_ERA6 or e[4] != "coin"]
    out = []
    for n, (name, say, state, lines, pic, note) in enumerate(eras, 1):
        block = [f'<section class="s-sec rm-sec" id="era-{n}" aria-labelledby="era-{n}-title">',
                 f'  <p class="label c-group c-next">Era {n} · {state}</p>',
                 f'  <h2 id="era-{n}-title">{name}</h2>']
        if say:
            block.append(f"  <p>{say}</p>")
        block.append('  <ul class="s-list">' + "".join(f"<li>{line}</li>" for line in lines) + "</ul>")
        for one in ((note,) if isinstance(note, str) else note or ()):
            block.append(f'  <p class="s-note">{one}</p>')
        block.append("</section>")
        out.append("\n".join(block))

    # The eras that are not written yet: one row each, with bars where the name will be and the one sentence that
    # is true. A screen reader hears "Era 8, not written yet", not the bars.
    first = len(eras) + 1
    rows = []
    for n, words in enumerate(ROADMAP_LOCKED, first):
        bars = "".join(f'<i class="rm-w{w}"></i>' for w in words)
        rows.append(f'    <li id="era-{n}"><b><span class="sr-only">Era {n}, not written yet</span><span class="rm-bars" aria-hidden="true">{bars}</span></b>'
                    f'<span>Still being written.</span><i class="label" aria-hidden="true">Era {n}</i></li>')
    locked = ""
    if rows:
        locked = ('<!-- Eras that are not written yet. They hold nothing: the owner writes them later, one at a time.\n'
                  '     make-pages.py writes these rows from its list ROADMAP_LOCKED. -->\n'
                  '<section class="s-sec rm-sec" aria-label="Eras that are not written yet">\n  <ul class="c-road">\n'
                  + "\n".join(rows) + "\n  </ul>\n</section>")
    return "\n\n".join(out), locked


def menu(current, root=""):
    def here(page):
        return ' aria-current="page"' if page == current else ""
    pages = "".join(f'<a href="{href}"{extra}>{name}</a>' for name, href, extra in (
        ("How it travels", f"{root}travels.html", here("travels")), ("Questions", f"{root}questions.html", here("questions")),
        ("Outages", f"{root}outages.html", here("outages")), ("Roadmap", f"{root}roadmap.html", here("roadmap")),
        ("Coin", f"{root}coin.html", here("coin")),
        ("Review", f"{root}review.html", here("review")), ("Code", CODE, ' rel="noopener"')))
    brand = f'<a class="s-brand" href="{root or "./"}"{here("home")}><img src="{root}favicon-dark.png" width="20" height="20" alt=""><span class="dots">DarkProof</span></a>'
    download = f'<a class="p-b p-press p-mini s-dl" href="{root}download.html"{here("download")}>Download</a>'
    lines = '<span class="s-burger" aria-hidden="true"><i></i><i></i></span>'
    return f"""<header class="s-nav">
  <div class="s-bar">
    {brand}
    <nav class="s-links" aria-label="Pages">
      <a href="{root}travels.html"{here('travels')}>How it travels</a>
      <a href="{root}questions.html"{here('questions')}>Questions</a>
      <a href="{root}outages.html"{here('outages')}>Outages</a>
      <a href="{root}roadmap.html"{here('roadmap')}>Roadmap</a>
      <a href="{root}coin.html"{here('coin')}>Coin</a>
      <a href="{root}review.html"{here('review')}>Review</a>
      <a href="{CODE}" rel="noopener">Code</a>
    </nav>
    {download}
    <!-- On a phone: one button that opens all the pages. It needs no script: the browser opens and closes the sheet
         (the popover attribute), also on a tap beside it or the Esc key. The sheet's first row repeats the bar, so
         the bar seems to unroll into the list. Where a browser can't do that, the row of chips above shows instead. -->
    <button class="p-b p-chip s-menu-btn" type="button" popovertarget="s-menu" aria-label="Menu: all pages">{lines}</button>
    <div class="s-menu" id="s-menu" popover>
      <div class="s-menu-top">
        {brand}
        {download}
        <button class="p-b p-chip s-menu-btn s-menu-x" type="button" popovertarget="s-menu" popovertargetaction="hide" aria-label="Close the menu">{lines}</button>
      </div>
      <nav class="s-menu-list" aria-label="Pages">{pages}</nav>
    </div>
  </div>
</header>"""


def footer(current, root=""):
    def here(page):
        return ' aria-current="page"' if page == current else ""
    return f"""<footer class="s-end" id="end">
  <div class="s-col">
    <p class="s-legal label"><a href="{root}privacy.html"{here('privacy')}>Privacy policy</a><a href="{root}terms.html"{here('terms')}>Terms of use</a><a href="mailto:support@darkproof.app">support@darkproof.app</a></p>
    <p class="s-legal-note label">This site uses no cookies, no trackers and no outside fonts or scripts.</p>
  </div>
</footer>"""


def sprite():
    """The icons, copied from the home page, for the pages that draw some."""
    home = (SITE / "index.html").read_text(encoding="utf-8")
    a, b = home.index("<!-- icons:start -->"), home.index("<!-- icons:end -->") + len("<!-- icons:end -->")
    return home[a:b] + "\n"


def page(name, *, title, description, csp, note, main, main_class="s-page", styles=(), scripts=(), index=True,
         canonical=True, icons=False, root="", og="website"):
    lines = ["<!doctype html>", '<html lang="en">', "<head>", '<meta charset="utf-8">',
             '<meta name="viewport" content="width=device-width, initial-scale=1">']
    if note:
        lines.append(f"<!-- {note} -->")
    lines += [f'<meta http-equiv="Content-Security-Policy" content="{csp}">', '<meta name="referrer" content="no-referrer">']
    if not index:
        lines.append('<meta name="robots" content="noindex">')
    lines += [f"<title>{title}</title>"]
    if description:
        lines.append(f'<meta name="description" content="{description}">')
    if canonical:
        url = "https://darkproof.app/" + name
        lines += [f'<link rel="canonical" href="{url}">', f'<meta property="og:type" content="{og}">',
                  f'<meta property="og:url" content="{url}">', f'<meta property="og:title" content="{title}">',
                  f'<meta property="og:description" content="{description}">',
                  '<meta property="og:image" content="https://darkproof.app/og.png">',
                  '<meta name="twitter:card" content="summary_large_image">']
    lines += [f'<link rel="icon" href="{root}favicon-dark.png?v=3" type="image/png" sizes="96x96" media="(prefers-color-scheme: dark)">',
              f'<link rel="icon" href="{root}favicon.png?v=3" type="image/png" sizes="96x96" media="(prefers-color-scheme: light)">',
              f'<link rel="icon" href="{root}favicon.svg?v=3" type="image/svg+xml" media="(prefers-color-scheme: light)">',
              f'<link rel="apple-touch-icon" href="{root}logo.png">',
              f'<link rel="preload" href="{root}fonts/Geist-Variable.woff2" as="font" type="font/woff2" crossorigin>',
              f'<link rel="preload" href="{root}fonts/GeistMono-Variable.woff2" as="font" type="font/woff2" crossorigin>']
    for sheet in ("base.css", "shell.css", "pieces.css") + tuple(styles):
        lines.append(f'<link rel="stylesheet" href="{root}{sheet}?v={V}">')
    for script in scripts:
        lines.append(f'<script src="{root}{script}?v={V}" defer></script>')
    lines += ["</head>", '<body class="simple">', '<a class="skip" href="#main">Skip to content</a>']
    out = "\n".join(lines) + "\n"
    if icons:
        out += sprite()
    out += "\n" + menu(name.split(".")[0], root) + "\n\n"
    out += f'<main id="main" class="{main_class}">\n{main.rstrip()}\n</main>\n\n'
    out += footer(name.split(".")[0], root) + "\n</body>\n</html>\n"
    (SITE / name).write_text(out, encoding="utf-8")
    print("wrote", name)


def content(name):
    return (HERE / "content" / name).read_text(encoding="utf-8")


# ---- The legal pages: the Markdown in the repository, word for word ----
def inline(text):
    t = html.escape(text, quote=False)
    t = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", t)
    t = re.sub(r"`([^`]+)`", r"<code>\1</code>", t)

    t = re.sub(r"\bhttps://[^\s<)]*[^\s<).,;:]", lambda m: '<a href="%s" rel="noopener">%s</a>' % (m.group(0), m.group(0)), t)
    t = re.sub(r"\b([\w.+-]+@darkproof\.app)\b", r'<a href="mailto:\1">\1</a>', t)
    return t


def render(md):
    out, para, depth = [], [], 0

    def flush():
        if para:
            out.append("<p>" + inline(" ".join(para)) + "</p>")
            para.clear()

    def close_lists(to):
        nonlocal depth
        while depth > to:
            out.append("</li></ul>")
            depth -= 1

    for line in md.splitlines():
        m = re.match(r"^( *)- (.*)$", line)
        if line.startswith("#"):
            flush(); close_lists(0)
            level = len(line) - len(line.lstrip("#"))
            out.append(f"<h{level}>{inline(line[level:].strip())}</h{level}>")
        elif m:
            flush()
            level = len(m.group(1)) // 2 + 1
            if level > depth:
                while depth < level:
                    out.append("<ul><li>")
                    depth += 1
            else:
                close_lists(level)
                out.append("</li><li>")
            out.append(inline(m.group(2)))
        elif not line.strip():
            flush(); close_lists(0)
        else:
            if depth:
                out.append(" " + inline(line.strip()))
            else:
                para.append(line.strip())
    flush(); close_lists(0)
    return "\n".join(out)


def legal(source, name, title, description):
    body = render((REPO / source).read_text(encoding="utf-8"))
    page(name, title=title, description=description, csp=CSP_STATIC, og="article",
         note=f"Generated from {source} by site-src/make-pages.py. Edit {source}, not this file.",
         main=f'<article class="s-doc">\n{body}\n</article>')


def patch_home():
    """The home page is written by hand; only its menu and footer come from here."""
    path = SITE / "index.html"
    t = path.read_text(encoding="utf-8")
    for mark, block in (("menu", menu("home")), ("footer", footer("home"))):
        a, b = f"<!-- shell:{mark} -->", f"<!-- /shell:{mark} -->"
        i, j = t.index(a) + len(a), t.index(b)
        t = t[:i] + "\n" + block + "\n" + t[j:]
    path.write_text(t, encoding="utf-8")
    print("patched index.html")


if __name__ == "__main__":
    page("download.html", title="Download DarkProof", csp=CSP_HOLDER,
         description="Early access test builds of DarkProof for Android, Windows and Mac, with the steps to install each one.",
         note="connect-src 'self': this page can reach this site (the check for the iPhone test build) and no other address.",
         main=content("download.html"), styles=("test-build.css",), scripts=("copy.js", "download.js", "test-build.js", "field.js"))
    page("travels.html", title="How DarkProof messages travel", csp=CSP_STATIC,
         description="Phone to phone when everything is down, through sealed relays when there is internet.",
         note=None, main=content("travels.html"))
    page("questions.html", title="Questions about DarkProof", csp=CSP_STATIC,
         description="Short answers about DarkProof: how it works with no internet, who can read your messages, what it costs.",
         note=None, main=content("questions.html"))
    # The outside review: zauth's report (site/zauth-report-2026-11-23.pdf, their file, byte for byte) and where each
    # of its findings stands. {V} and {CODE} in the content are filled in here.
    page("review.html", title="Outside review of DarkProof by zauth", csp=CSP_STATIC,
         description="zauth looked for weaknesses in DarkProof's code in November 2026: the report, its 13 findings, and where each one stands.",
         note=None, main=content("review.html").replace("{V}", V).replace("{CODE}", CODE), styles=("review.css",))
    # The roadmap: what is live, what is being built, then the eras. Its one script draws the background.
    eras, locked = roadmap_parts()
    page("roadmap.html", title="DarkProof roadmap", csp=CSP_SCRIPT,
         description="What works in DarkProof today, what is being built, and what is planned after it, era by era. Plans, not promises, with no dates.",
         note="connect-src 'none': this page's one script draws the background and can't send anything anywhere.",
         main=content("roadmap.html").replace("{ERAS}", eras).replace("{LOCKED}", locked),
         styles=("coin.css", "roadmap.css"), scripts=("field.js",))
    page("join.html", title="Join a group on DarkProof", csp=CSP_SCRIPT, index=False, canonical=False,
         description="You were invited to a DarkProof group. DarkProof is a free messaging app that works without internet.",
         note="connect-src 'none': this page can't send anything anywhere, so the invite in the #fragment stays in the browser.",
         main=content("join.html"), scripts=("join.js", "field.js"))
    page("404.html", title="Page not found · DarkProof", csp=CSP_STATIC, index=False, canonical=False, description="",
         note="Served for any address that does not exist, at any depth, so every address in it starts at the root.",
         main=content("404.html"), root="/")
    page("outages.html", title="Internet outages around the world | DarkProof", csp=CSP_OUTAGES,
         description="A globe of the countries where internet connectivity dropped in the last 24 hours, from IODA measurements, renewed every hour.",
         note="connect-src 'self': this page reads outages.json from this site and can reach no other address.",
         main=content("outages.html"), styles=("outages.css",), scripts=("outage-map.js", "globe.js", "outages.js", "field.js"))
    page("darkroom.html", title="The dark room | DarkProof", csp=CSP_DARKROOM, index=False, canonical=False,
         description="For holders: an assistant with no filter that runs in your own browser.",
         note="This page may run WebAssembly (the AI engine, served from this site) and may reach three places: this site (the\n     holder check), huggingface.co and its file servers under hf.co (the model). Nothing typed here is sent anywhere.",
         main=content("darkroom.html"), styles=("demo.css", "darkroom.css"), scripts=("copy.js", "holder.js", "darkroom.js", "field.js"), icons=True)
    page("coin.html", title="The DarkProof coin", csp=CSP_HOLDER,
         description="What the DarkProof coin opens for holders, its contract address, what is being built, and notes from holders.",
         note="connect-src 'self': this page can reach this site (the holder check and the holders' notes) and no other address.",
         main=content("coin.html"), styles=("darkroom.css", "coin.css"), scripts=("copy.js", "holder.js", "coin.js", "notes.js", "field.js"), icons=True)
    legal("PRIVACY.md", "privacy.html", "DarkProof privacy policy",
          "What DarkProof keeps on your phone, what it sends, and to whom.")
    legal("TERMS.md", "terms.html", "DarkProof terms of use",
          "The terms for using the DarkProof app and website: what it is, the rules for using it, and its limits.")
    patch_home()
