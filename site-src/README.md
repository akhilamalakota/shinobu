# site-src: what writes the website

The website itself is `../site/`: that folder, and only that folder, is what gets uploaded. This folder holds the
pages' sources and the tools, on purpose outside `site/`, so none of it can be uploaded by mistake.

| Here | What it is |
|---|---|
| `make-pages.py` | Writes ten of the eleven pages into `../site/`, and the menu and footer of the home page. Holds the one menu, the one footer, and each page's Content-Security-Policy line. |
| `content/` | The part of each page that is its own: `download.html`, `travels.html`, `questions.html`, `join.html`, `outages.html`, `darkroom.html`, `coin.html`, `review.html`, `roadmap.html`, `404.html`. Plain HTML, what goes inside `<main>`. The roadmap's eras are not in its file: they are the list `ROADMAP_ERAS` in `make-pages.py`, which numbers them and draws their dot pictures. |
| `serve.py` | A preview server that never lets the browser keep a copy. |
| `GO-LIVE.md` | What is prepared, how to go live, what to check right after, how to go back. |

After changing a file in `content/`, the shell in `make-pages.py`, `../PRIVACY.md` or `../TERMS.md`, run from the
repository root:

```bash
python3 site-src/make-pages.py
```

To look at the site before it goes live:

```bash
python3 site-src/serve.py 4173
```

Then open http://localhost:4173/. The preview runs no PHP and knows no short addresses (`/join`, `/download`), so use
the long ones there (`join.html`, `download.html`).

The home page (`../site/index.html`) is written by hand. When the generator's version number `V` is raised, raise
the same number in the home page's own links (`?v=`).
