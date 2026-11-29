#!/usr/bin/env python3
"""Serves the site on 127.0.0.1 for looking at it before it goes live:

    python3 site-src/serve.py [port] [folder]        4173 and ../site if none is given

Like `python3 -m http.server`, but it tells the browser never to keep a copy. Without that a browser reuses the
styles and scripts it fetched earlier for some minutes, and an edited file does not show at the next reload.
(The live site does the same for pages, styles and scripts, through its .htaccess.)

It runs no PHP and knows no short addresses: holder.php, outages-refresh.php and /join, /download and the like
only work on the real server.
"""
import functools
import http.server
import pathlib
import sys


class Handler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store")
        super().end_headers()


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 4173
    here = pathlib.Path(__file__).resolve().parent
    folder = pathlib.Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else here.parent / "site"
    handler = functools.partial(Handler, directory=str(folder))
    http.server.ThreadingHTTPServer(("127.0.0.1", port), handler).serve_forever()
