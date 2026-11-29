#!/usr/bin/env python3
"""Draws the ASCII field behind the pages: the apps' "style C" background, typed out in monospace characters that
are denser where the picture is brighter.

    python3 site-src/make-backdrop.py              writes site/backdrop-wide.svg and site/backdrop-narrow.svg
    python3 site-src/make-backdrop.py <folder>     writes them into another folder, to try a change first

The rules that show them are at the end of site/base.css. After a change to the pictures, raise the "?v=" number on
both addresses there, because browsers may keep a picture for a week.

The maths is the apps' own (ios/BlackoutCore/.../AsciiField.swift, the same as darkproof-app-design/backgrounds.html):
gradient noise shaped into clouds, one soft light, a diagonal light streak, an 8x8 Bayer threshold that turns each
cell's brightness into one of ten characters. The apps' default choices are used: Classic characters, Medium density
(cells of 11 x 19), Grey, clouds and streak together. How much of it shows (the apps' "strength") is the opacity in
site/base.css.

What is the website's own is where the light sits, because a page is not an app screen:
  - wide (900 px and up): the picture hangs from the top, centred. It is thinned out behind the column of text in the
    middle, so the field lives in the empty margins and the streak crosses behind the text as a few dim characters.
  - narrow: the picture hangs from the bottom right corner of the screen, as on the phone apps (the light low on the
    right), and thins out toward the top, so titles sit on black.

Why SVG text, not a script on a canvas: five of the pages allow no script at all, and the field has to be the same on
every page. A picture needs none. It is also sharp on every screen and small (the characters are text). Nothing moves,
so there is nothing to stop for visitors who ask for less motion. The file uses only the visitor's own monospace font.
"""
import math
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
SITE = HERE.parent / "site"

CELL_W, CELL_H = 11, 19            # Medium density: 11 wide, 1.75 times as tall (rounded), as in the apps
FONT = CELL_W * 1.375              # the apps' font size for the characters
STEPS = " .:-=+*#%@"               # Classic: one character per brightness step, step 0 stays empty
INK_DIM, INK_BRIGHT, INK_SCALE = 0x2A, 0x56, 0.86   # Grey: the dimmest and brightest step, and the set's ink share
FONTS = "ui-monospace,SFMono-Regular,Menlo,Consolas,'Liberation Mono',monospace"

M32 = 0xFFFFFFFF


def imul(a, b):
    return (a * b) & M32


def ihash(x, y, s):
    h = imul(x & M32, 0x27D4EB2D) ^ imul(y & M32, 0x165667B1) ^ imul(s & M32, 0x9E3779B1)
    h = imul(h ^ (h >> 15), 0x85EBCA6B)
    h = imul(h ^ (h >> 13), 0xC2B2AE35)
    return h ^ (h >> 16)


GRAD = [(math.cos(i / 256 * 2 * math.pi), math.sin(i / 256 * 2 * math.pi)) for i in range(256)]


def clamp(x, a, b):
    return a if x < a else b if x > b else x


def smooth(e0, e1, x):
    t = clamp((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def noise(x, y, period, seed):
    """Gradient noise, repeating every `period` units across x."""
    xi, yi = math.floor(x), math.floor(y)
    xf, yf = x - xi, y - yi
    x0, x1 = (xi % period, (xi + 1) % period) if period else (xi, xi + 1)
    g00, g10 = GRAD[ihash(x0, yi, seed) & 255], GRAD[ihash(x1, yi, seed) & 255]
    g01, g11 = GRAD[ihash(x0, yi + 1, seed) & 255], GRAD[ihash(x1, yi + 1, seed) & 255]
    n00 = g00[0] * xf + g00[1] * yf
    n10 = g10[0] * (xf - 1) + g10[1] * yf
    n01 = g01[0] * xf + g01[1] * (yf - 1)
    n11 = g11[0] * (xf - 1) + g11[1] * (yf - 1)
    u = xf * xf * xf * (xf * (xf * 6 - 15) + 10)
    v = yf * yf * yf * (yf * (yf * 6 - 15) + 10)
    a, b = n00 + (n10 - n00) * u, n01 + (n11 - n01) * u
    return a + (b - a) * v


def fbm(x, y, octaves, period, seed):
    total, amp, norm, f = 0.0, 1.0, 0.0, 1
    for o in range(octaves):
        total += amp * noise(x * f, y * f, period * f, seed + o * 31)
        norm += amp
        amp *= 0.5
        f *= 2
    return total / norm


def cloud_field(fw, fh, aspect, period, seed):
    """Domain-warped fractal noise, shaped into cumulus whose tops are lit from above. Values 0..1, row by row."""
    raw, lo, hi = [0.0] * (fw * fh), math.inf, -math.inf
    for y in range(fh):
        ny = (y + 0.5) / fh * aspect * period
        for x in range(fw):
            nx = (x + 0.5) / fw * period
            wx = fbm(nx + 5.2, ny + 1.3, 2, period, seed + 101)
            wy = fbm(nx + 1.7, ny + 9.2, 2, period, seed + 202)
            n = fbm(nx + 0.8 * wx, ny + 0.8 * wy, 5, period, seed)
            raw[y * fw + x] = n
            lo, hi = min(lo, n), max(hi, n)
    inv = 1 / ((hi - lo) or 1)
    out = [0.0] * (fw * fh)
    for y in range(fh):
        row, up, down = y * fw, max(0, y - 1) * fw, min(fh - 1, y + 1) * fw
        for x in range(fw):
            n = (raw[row + x] - lo) * inv
            cloud = smooth(0.4, 0.88, n)
            lit = clamp(0.5 + (raw[down + x] - raw[up + x]) * inv * 5, 0, 1)
            out[row + x] = min(1, cloud * (0.45 + 0.55 * lit) + 0.1 * n * n)
    return out


def bayer8():
    base = [[0, 2], [3, 1]]
    m = base
    while len(m) < 8:
        n = len(m)
        m = [[4 * m[i % n][j % n] + base[i // n][j // n] for j in range(2 * n)] for i in range(2 * n)]
    return [(v + 0.5) / 64 for row in m for v in row]


BAYER = bayer8()


def streak_glow(d, width, along):
    """The streak's brightness `d` pixels from its centre line: a core and two wider halos."""
    q = d * d / (width * width)
    return (0.55 * math.exp(-q) + 0.25 * math.exp(-q / 16) + 0.08 * math.exp(-q / 100)) * (0.2 + 0.8 * along)


# ---- Wide: hangs from the top, centred -------------------------------------------------------------------------
WIDE_COLS, WIDE_ROWS = 218, 74     # 2398 x 1406: wider screens show black beyond it, and its edges fade out


def wide_value(x, y, cloud):
    w, h = WIDE_COLS * CELL_W, WIDE_ROWS * CELL_H
    cx = w / 2
    # One light, in the right margin: the clouds show there and stay faint elsewhere.
    dx, dy = x - (cx + 640), y - 300
    light = 0.16 + 0.84 * math.exp(-(dx * dx + dy * dy) / (2 * 520 * 520))
    # The streak: from the lower left to the upper right, through the middle of the screen.
    t = clamp((x - (cx - 1150)) / 2300, 0, 1)
    along = math.sin(math.pi * t)
    yc = 430 - 0.30 * (x - cx) + 36 * along
    slope = -0.30 + 36 * math.pi / 2300 * math.cos(math.pi * t)
    d = (y - yc) / math.sqrt(1 + slope * slope)
    streak = streak_glow(d, 10 + 26 * along, along)
    # Where it thins out: under the menu at the top, toward the bottom and the sides (no edge ever shows), and behind
    # the column of text (560 px, 720 at its widest). There the clouds all but go, and the streak stays as a line of
    # dim characters, so it still reads as one streak from margin to margin.
    top = 0.2 + 0.8 * smooth(40, 200, y)
    edges = (1 - smooth(950, 1380, y)) * smooth(0, 260, x) * smooth(0, 260, w - x)
    beside = smooth(300, 480, abs(x - cx))
    return (cloud * light * 0.95 * (0.10 + 0.90 * beside) + streak * 1.1 * (0.34 + 0.66 * beside)) * top * edges


# ---- Narrow: hangs from the bottom right corner, like the phone apps ---------------------------------------------
NARROW_COLS, NARROW_ROWS = 82, 74  # 902 x 1406: covers every screen under 900 px wide, tablets on end included
PHONE_W, PHONE_H = 390, 844        # the apps' phone screen, laid into the corner: the light and streak are placed in it
NARROW_CAP = 0.5                   # the brightest a narrow cell gets, of 1: about the fifth of the nine characters


def narrow_value(x, y, cloud):
    w, h = NARROW_COLS * CELL_W, NARROW_ROWS * CELL_H
    u, v = (x - (w - PHONE_W)) / PHONE_W, (y - (h - PHONE_H)) / PHONE_H
    # The apps' phone light: brightest low on the right, never fully dark elsewhere.
    dx, dy = u - 0.72, (v - 0.8) * PHONE_H / PHONE_W
    light = 0.14 + 0.86 * math.exp(-(dx * dx + dy * dy) / (2 * 0.5 * 0.5))
    # The apps' phone streak, near the bottom.
    uc = clamp(u, 0, 1)
    along = math.sin(math.pi * uc)
    vc = 0.97 - 0.36 * u + 0.05 * math.sin(math.pi * u)
    slope = (-0.36 + 0.05 * math.pi * math.cos(math.pi * u)) * PHONE_H / PHONE_W
    d = (v - vc) * PHONE_H / math.sqrt(1 + slope * slope)
    streak = streak_glow(d, 8 + 18 * along, along)
    # Thins out toward the top of the screen, whatever its height. And it is held down: on a narrow screen the text
    # fills the width and sits right on this field, with no cards over it as in the apps, so the streak stops at the
    # middle characters ("=", "+") and never reaches the heavy ones ("#", "%", "@").
    rise = 0.10 + 0.90 * smooth(h - 800, h - 420, y)
    top_edge = smooth(0, 300, y)
    value = (cloud * light * 0.95 + streak * 1.1) * rise * top_edge
    return NARROW_CAP * math.tanh(value / NARROW_CAP)


def cells(cols, rows, period, value):
    """Each cell's brightness step, 0 (empty) to 9, row by row."""
    aspect = (rows * CELL_H) / (cols * CELL_W)
    clouds = cloud_field(cols, rows, aspect, period, 11)
    n, out = len(STEPS), []
    for y in range(rows):
        for x in range(cols):
            val = value((x + 0.5) * CELL_W, (y + 0.5) * CELL_H, clouds[y * cols + x])
            k = math.floor(val * (n - 1) + BAYER[((y & 7) << 3) + (x & 7)])
            out.append(0 if k < 1 else min(k, n - 1))
    return out


def ink(step):
    t = (step - 1) / (len(STEPS) - 2)
    c = round((INK_DIM + (INK_BRIGHT - INK_DIM) * t) * INK_SCALE)
    return f"#{c:02x}{c:02x}{c:02x}"


def svg(cols, rows, steps):
    """One <text> per row and brightness step, every character at its own cell: the grid holds in any monospace font."""
    w, h = cols * CELL_W, rows * CELL_H
    out = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="0 0 {w} {h}">',
           "<!-- Made by site-src/make-backdrop.py. Do not edit by hand. -->",
           f'<g font-family="{FONTS}" font-size="{FONT:g}" text-anchor="middle" transform="translate({CELL_W / 2:g} 0)">']
    for k in range(1, len(STEPS)):
        lines = []
        for y in range(rows):
            xs = [x * CELL_W for x in range(cols) if steps[y * cols + x] == k]
            if xs:
                lines.append(f'<text y="{y * CELL_H + 15}" x="{" ".join(map(str, xs))}">{STEPS[k] * len(xs)}</text>')
        if lines:
            out.append(f'<g fill="{ink(k)}">' + "".join(lines) + "</g>")
    out += ["</g>", "</svg>"]
    return "\n".join(out) + "\n"


def write(folder):
    folder = pathlib.Path(folder)
    for name, cols, rows, period, value in (("backdrop-wide.svg", WIDE_COLS, WIDE_ROWS, 7, wide_value),
                                            ("backdrop-narrow.svg", NARROW_COLS, NARROW_ROWS, 5, narrow_value)):
        steps = cells(cols, rows, period, value)
        text = svg(cols, rows, steps)
        (folder / name).write_text(text, encoding="utf-8")
        filled = sum(1 for s in steps if s)
        print(f"wrote {name}: {cols * CELL_W} x {rows * CELL_H}, {filled} of {len(steps)} cells, {len(text.encode()) // 1024} KB")


if __name__ == "__main__":
    if len(sys.argv) > 2:
        sys.exit(__doc__)
    write(sys.argv[1] if len(sys.argv) == 2 else SITE)
