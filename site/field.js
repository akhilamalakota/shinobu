/* The field behind the pages, alive: the same picture of monospace characters as backdrop-wide.svg, drawn on a canvas
   so that two things can happen. The clouds drift very slowly, and the characters get brighter and denser in a soft
   circle around the pointer.

   It is today's picture that moves: the maths is site-src/make-backdrop.py's (the apps' own), ported line by line,
   and with no drift and no pointer it gives the same character in every cell (site-src/test-field.mjs checks that).
   The light, the streak and the thinning behind the column of text stay where they are; only the clouds' texture
   moves through them, sideways, and it repeats across the picture's width, so it never runs out.

   Where it runs: on a screen 900px wide or more, with a mouse or a trackpad, on the pages that load this file.
   Everywhere else the still picture stays (the rules at the end of base.css): on phones and tablets, which have no
   pointer and should not spend their battery on it; on the pages that allow no script; for visitors who ask for less
   motion or more contrast, or who use their own colours; and on paper.

   Text stays as readable as it is: within 380px of the middle of the page, where every page's text is, the pointer
   changes nothing at all. The glow grows from there to full strength 520px out, in the empty margins.

   What it costs is kept small: one canvas the size of the window, at most one and a half device pixels per pixel;
   two or three pictures a second while only the clouds move, twenty-five while the pointer does; nothing at all while the tab is hidden.
   It listens to no scrolling. It reads nothing and sends nothing. */
(function () {
  "use strict";
  var CW = 11, CH = 19, COLS = 218, ROWS = 74, PERIOD = 7, SEED = 11, STEPS = " .:-=+*#%@";
  var W = COLS * CW, H = ROWS * CH, CX = W / 2;
  var INK_DIM = 0x2A, INK_BRIGHT = 0x56, INK_SCALE = 0.86;
  var FONT = (CW * 1.375) + "px ui-monospace,SFMono-Regular,Menlo,Consolas,'Liberation Mono',monospace";
  var NEAR = 380, FAR = 520;          // from the middle of the page: no glow inside NEAR, all of it beyond FAR
  var GLOW_SPREAD = 22000;            // the glow is exp(-d * d / GLOW_SPREAD): a soft circle of about 150px
  var GLOW_DENSER = 0.65, GLOW_BRIGHTER = 92;   // at its middle: this much more of the picture's value, this much more ink
  var DRIFT = 0.2;                    // cells a second: the whole width passes in about eighteen minutes

  /* ---- The picture's maths (make-backdrop.py) ---- */
  function ihash(x, y, s) {
    var h = Math.imul(x, 0x27D4EB2D) ^ Math.imul(y, 0x165667B1) ^ Math.imul(s, 0x9E3779B1);
    h = Math.imul(h ^ (h >>> 15), 0x85EBCA6B);
    h = Math.imul(h ^ (h >>> 13), 0xC2B2AE35);
    return (h ^ (h >>> 16)) & 255;
  }
  var GX = new Float64Array(256), GY = new Float64Array(256);
  for (var gi = 0; gi < 256; gi++) { GX[gi] = Math.cos(gi / 256 * 2 * Math.PI); GY[gi] = Math.sin(gi / 256 * 2 * Math.PI); }
  function clamp(x, a, b) { return x < a ? a : x > b ? b : x; }
  function smooth(e0, e1, x) { var t = clamp((x - e0) / (e1 - e0), 0, 1); return t * t * (3 - 2 * t); }
  function mod(a, n) { return ((a % n) + n) % n; }
  function noise(x, y, period, seed) {
    var xi = Math.floor(x), yi = Math.floor(y), xf = x - xi, yf = y - yi;
    var x0 = mod(xi, period), x1 = mod(xi + 1, period);
    var a = ihash(x0, yi, seed), b = ihash(x1, yi, seed), c = ihash(x0, yi + 1, seed), d = ihash(x1, yi + 1, seed);
    var n00 = GX[a] * xf + GY[a] * yf, n10 = GX[b] * (xf - 1) + GY[b] * yf;
    var n01 = GX[c] * xf + GY[c] * (yf - 1), n11 = GX[d] * (xf - 1) + GY[d] * (yf - 1);
    var u = xf * xf * xf * (xf * (xf * 6 - 15) + 10), v = yf * yf * yf * (yf * (yf * 6 - 15) + 10);
    var p = n00 + (n10 - n00) * u, q = n01 + (n11 - n01) * u;
    return p + (q - p) * v;
  }
  function fbm(x, y, octaves, period, seed) {
    var total = 0, amp = 1, norm = 0, f = 1;
    for (var o = 0; o < octaves; o++) { total += amp * noise(x * f, y * f, period * f, seed + o * 31); norm += amp; amp *= 0.5; f *= 2; }
    return total / norm;
  }
  // The clouds: warped fractal noise shaped into cumulus lit from above, 0..1 for every cell. It repeats across x.
  function cloudField() {
    var n = COLS * ROWS, raw = new Float64Array(n), out = new Float32Array(n), lo = Infinity, hi = -Infinity;
    var aspect = H / W, x, y;
    for (y = 0; y < ROWS; y++) {
      var ny = (y + 0.5) / ROWS * aspect * PERIOD;
      for (x = 0; x < COLS; x++) {
        var nx = (x + 0.5) / COLS * PERIOD;
        var wx = fbm(nx + 5.2, ny + 1.3, 2, PERIOD, SEED + 101), wy = fbm(nx + 1.7, ny + 9.2, 2, PERIOD, SEED + 202);
        var v = fbm(nx + 0.8 * wx, ny + 0.8 * wy, 5, PERIOD, SEED);
        raw[y * COLS + x] = v;
        if (v < lo) lo = v;
        if (v > hi) hi = v;
      }
    }
    var inv = 1 / ((hi - lo) || 1);
    for (y = 0; y < ROWS; y++) {
      var row = y * COLS, up = Math.max(0, y - 1) * COLS, down = Math.min(ROWS - 1, y + 1) * COLS;
      for (x = 0; x < COLS; x++) {
        var m = (raw[row + x] - lo) * inv, cloud = smooth(0.4, 0.88, m);
        var lit = clamp(0.5 + (raw[down + x] - raw[up + x]) * inv * 5, 0, 1);
        out[row + x] = Math.min(1, cloud * (0.45 + 0.55 * lit) + 0.1 * m * m);
      }
    }
    return out;
  }
  var BAYER = (function () {
    var base = [[0, 2], [3, 1]], m = base;
    while (m.length < 8) {
      var n = m.length, next = [];
      for (var i = 0; i < 2 * n; i++) { next.push([]); for (var j = 0; j < 2 * n; j++) next[i].push(4 * m[i % n][j % n] + base[Math.floor(i / n)][Math.floor(j / n)]); }
      m = next;
    }
    var flat = new Float32Array(64);
    for (var r = 0; r < 8; r++) for (var c = 0; c < 8; c++) flat[r * 8 + c] = (m[r][c] + 0.5) / 64;
    return flat;
  })();
  function streakGlow(d, width, along) {
    var q = d * d / (width * width);
    return (0.55 * Math.exp(-q) + 0.25 * Math.exp(-q / 16) + 0.08 * Math.exp(-q / 100)) * (0.2 + 0.8 * along);
  }
  // What stays in place, for every cell: how much of the clouds shows there (A), the streak (S), and how much of
  // the pointer's glow may show (L: none behind the text, all of it in the margins).
  var clouds, A, S, L;
  function prepare() {
    var n = COLS * ROWS;
    clouds = cloudField(); A = new Float32Array(n); S = new Float32Array(n); L = new Float32Array(n);
    for (var cy = 0; cy < ROWS; cy++) for (var cx = 0; cx < COLS; cx++) {
      var x = (cx + 0.5) * CW, y = (cy + 0.5) * CH;
      var dx = x - (CX + 640), dy = y - 300, light = 0.16 + 0.84 * Math.exp(-(dx * dx + dy * dy) / (2 * 520 * 520));
      var t = clamp((x - (CX - 1150)) / 2300, 0, 1), along = Math.sin(Math.PI * t);
      var yc = 430 - 0.30 * (x - CX) + 36 * along, slope = -0.30 + 36 * Math.PI / 2300 * Math.cos(Math.PI * t);
      var d = (y - yc) / Math.sqrt(1 + slope * slope), streak = streakGlow(d, 10 + 26 * along, along);
      var top = 0.2 + 0.8 * smooth(40, 200, y), edges = (1 - smooth(950, 1380, y)) * smooth(0, 260, x) * smooth(0, 260, W - x);
      var beside = smooth(300, 480, Math.abs(x - CX)), i = cy * COLS + cx;
      A[i] = light * 0.95 * (0.10 + 0.90 * beside) * top * edges;
      S[i] = streak * 1.1 * (0.34 + 0.66 * beside) * top * edges;
      L[i] = smooth(NEAR, FAR, Math.abs(x - CX));
    }
  }
  // One cell's step, 0 (empty) to 9, with the clouds moved `off` cells to the left.
  function cloudAt(cx, cy, off) {
    var f = Math.floor(off), frac = off - f, row = cy * COLS;
    var a = clouds[row + mod(cx + f, COLS)];
    return frac ? a + (clouds[row + mod(cx + f + 1, COLS)] - a) * frac : a;
  }
  function stepOf(value, cx, cy) {
    var k = Math.floor(value * 9 + BAYER[((cy & 7) << 3) + (cx & 7)]);
    return k < 1 ? 0 : k > 9 ? 9 : k;
  }
  function inkOf(step) { return Math.round((INK_DIM + (INK_BRIGHT - INK_DIM) * ((step - 1) / 8)) * INK_SCALE); }

  // For the check in site-src/test-field.mjs: every cell's step with no drift and no pointer.
  if (typeof module === "object" && module.exports) {
    module.exports = { still: function () { prepare(); var out = []; for (var y = 0; y < ROWS; y++) for (var x = 0; x < COLS; x++) { var i = y * COLS + x; out.push(stepOf(cloudAt(x, y, 0) * A[i] + S[i], x, y)); } return out; }, cols: COLS, rows: ROWS };
    return;
  }

  /* ---- The canvas ---- */
  if (!window.matchMedia || !window.requestAnimationFrame) return;
  var fits = window.matchMedia("(min-width: 900px) and (hover: hover) and (pointer: fine)");
  var quiet = window.matchMedia("(prefers-reduced-motion: reduce), (prefers-contrast: more), (forced-colors: active)");
  var canvas = null, ctx = null, vw = 0, vh = 0, x0 = 0, running = false, timer = 0, raf = 0;
  var started = 0, lastDraw = 0, off = 0;
  var px = 0, py = 0, gx = 0, gy = 0, glow = 0, inside = false, movedAt = 0;
  var COLOR = [];
  for (var ci = 0; ci < 256; ci++) COLOR.push("rgb(" + ci + "," + ci + "," + ci + ")");

  function size() {
    var dpr = Math.min(1.5, window.devicePixelRatio || 1);
    vw = window.innerWidth; vh = window.innerHeight;
    canvas.width = Math.round(vw * dpr); canvas.height = Math.round(vh * dpr);
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.font = FONT; ctx.textAlign = "center"; ctx.textBaseline = "alphabetic";
    x0 = (vw - W) / 2;                  // the picture hangs from the top, centred, as the still one does
  }
  function draw(now) {
    var dt = lastDraw ? Math.min(0.5, (now - lastDraw) / 1000) : 0;
    lastDraw = now;
    off += DRIFT * dt;
    // The glow follows the pointer a little behind it, and comes and goes softly.
    var want = inside ? 1 : 0;
    glow += (want - glow) * Math.min(1, dt * 6);
    if (glow < 0.004 && !inside) glow = 0;
    gx += (px - gx) * Math.min(1, dt * 14); gy += (py - gy) * Math.min(1, dt * 14);
    var mx = gx - x0, my = gy;          // the pointer, in the picture's own pixels
    var first = Math.max(0, Math.floor(-x0 / CW)), last = Math.min(COLS, Math.ceil((vw - x0) / CW)), rows = Math.min(ROWS, Math.ceil(vh / CH));
    var style = -1;
    ctx.clearRect(0, 0, vw, vh);
    for (var cy = 0; cy < rows; cy++) {
      var y = cy * CH + 15, yc = (cy + 0.5) * CH, ddy = yc - my;
      for (var cx = first; cx < last; cx++) {
        var i = cy * COLS + cx, value = cloudAt(cx, cy, off) * A[i] + S[i], lift = 0;
        if (glow && L[i]) {
          var ddx = (cx + 0.5) * CW - mx, g = Math.exp(-(ddx * ddx + ddy * ddy) / GLOW_SPREAD);
          if (g > 0.01) { lift = g * glow * L[i]; value += lift * GLOW_DENSER; }
        }
        var step = stepOf(value, cx, cy);
        if (!step) continue;
        var ink = inkOf(step) + Math.round(lift * GLOW_BRIGHTER);
        if (ink !== style) { ctx.fillStyle = COLOR[ink > 255 ? 255 : ink]; style = ink; }
        ctx.fillText(STEPS.charAt(step), x0 + cx * CW + CW / 2, y);
      }
    }
  }
  function frame(now) {
    raf = 0;
    if (!running) return;
    draw(now);
    if (!started) { started = 1; document.documentElement.classList.add("ascii-live"); }   // the still picture steps back
    // Two or three pictures a second for the clouds alone; twenty-five while the pointer moves or the glow is changing.
    var busy = now - movedAt < 400 || (glow > 0 && glow < 0.996) || Math.abs(px - gx) + Math.abs(py - gy) > 0.5;
    timer = window.setTimeout(function () { timer = 0; if (running) raf = window.requestAnimationFrame(frame); }, busy ? 40 : 400);
  }
  function wake() {
    if (running && timer) { window.clearTimeout(timer); timer = 0; raf = window.requestAnimationFrame(frame); }
  }
  function start() {
    if (running || document.hidden || !fits.matches || quiet.matches) return;
    if (!canvas) {
      canvas = document.createElement("canvas"); ctx = canvas.getContext && canvas.getContext("2d");
      if (!ctx) { canvas = null; return; }
      canvas.className = "ascii-field"; canvas.setAttribute("aria-hidden", "true");
      document.body.insertBefore(canvas, document.body.firstChild);
      prepare();
    }
    size(); running = true; lastDraw = 0;
    raf = window.requestAnimationFrame(frame);
  }
  function stop(forGood) {
    running = false;
    if (timer) { window.clearTimeout(timer); timer = 0; }
    if (raf) { window.cancelAnimationFrame(raf); raf = 0; }
    if (forGood && canvas) {            // back to the still picture
      started = 0; document.documentElement.classList.remove("ascii-live");
      ctx.clearRect(0, 0, vw, vh);
    }
  }
  function decide() { if (fits.matches && !quiet.matches) start(); else stop(true); }

  window.addEventListener("pointermove", function (e) {
    if (e.pointerType && e.pointerType !== "mouse") return;
    if (!inside) { gx = e.clientX; gy = e.clientY; }
    px = e.clientX; py = e.clientY; inside = true; movedAt = window.performance.now();
    wake();
  }, { passive: true });
  document.documentElement.addEventListener("pointerleave", function () { inside = false; movedAt = window.performance.now(); wake(); });
  window.addEventListener("blur", function () { inside = false; movedAt = window.performance.now(); wake(); });
  window.addEventListener("resize", function () { if (running) { size(); lastDraw = 0; wake(); } });
  document.addEventListener("visibilitychange", function () { if (document.hidden) stop(false); else decide(); });
  [fits, quiet].forEach(function (q) { if (q.addEventListener) q.addEventListener("change", decide); else if (q.addListener) q.addListener(decide); });

  // The page comes first: the still picture is already there, and this takes over a moment after everything loaded.
  function begin() { window.setTimeout(decide, 250); }
  if (document.readyState === "complete") begin(); else window.addEventListener("load", begin);
})();
