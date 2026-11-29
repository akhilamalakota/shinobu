// DRAFT, second version: the simpler home page. Seven small jobs, each on its own, so one can go without the others:
//   1. the main button names the visitor's device, with that build's size in the fine print;
//   2. the ribbon's two rows are doubled, so they can drift without a gap, and held until they should move;
//   3. the switch of the demo tells the bars and dots around it whether the network is on (piece 13);
//   4. the decode line settles from scrambled letters into its sentence (piece 14);
//   5. the device cards light up toward the pointer (piece 15);
//   6. the demo phone and the two small phones get their thickness, and turn (pieces 19 and 21);
//   7. the floating bar shows once the main button has scrolled away, and never over something you can tap.
// Without JavaScript the button says "Get Shinobu", all four devices are listed, the ribbon stands still, the
// decode line is plain, the phones are flat and there is no floating bar. The typing dots, the messages' pop and
// the small phones' flying message need no script.
// Nothing is stored and nothing is sent (Content-Security-Policy: connect-src 'none').
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var each = function (sel, f) { Array.prototype.forEach.call(document.querySelectorAll(sel), f); };
  var reduce = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var watching = "IntersectionObserver" in window;

  // 1. The visitor's device. Only devices with a ready test build get their name on the button: the iPhone has none.
  var ua = navigator.userAgent || "";
  var platform = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || "";
  var touchMac = /Mac/i.test(platform) && navigator.maxTouchPoints > 1; // an iPad that says it is a Mac
  var os = /Android/i.test(ua) ? "android"
    : /iPhone|iPad|iPod/i.test(ua) || touchMac ? "iphone"
    : /Win/i.test(platform) || /Windows/i.test(ua) ? "windows"
    : /Mac/i.test(platform) ? "mac"
    : "";
  var mine = os && document.querySelector('.s-also [data-os="' + os + '"][data-fine]');
  var text = $("get-text"), fineA = $("fine-a"), fineB = $("fine-b"), fineDot = $("fine-dot");
  if (mine && text && fineA && fineB && fineDot) {
    text.textContent = "Get Shinobu for " + mine.textContent;
    text.parentNode.setAttribute("href", "download.html#" + os); // straight to that device on the download page
    fineA.textContent = "Early access test build";
    fineB.textContent = mine.getAttribute("data-fine");
    fineB.hidden = fineDot.hidden = false;
    mine.hidden = true; // its place is the main button now
  }

  // 2. The ribbon
  var ribbon = $("ribbon");
  if (ribbon) {
    each("#ribbon .p-track", function (track) {
      Array.prototype.slice.call(track.children).forEach(function (card) { track.appendChild(card.cloneNode(true)); });
    });
    // With reduced motion the rows are full but stand still. Otherwise they drift while the ribbon is in view. On a
    // phone they start only once the whole ribbon is in view, so they never move together with the main button's
    // band of light on the first screen.
    if (!reduce && watching) {
      var narrow = window.matchMedia("(max-width: 720px)");
      if (!narrow.matches) ribbon.classList.add("p-run");
      new IntersectionObserver(function (entries) {
        var e = entries[entries.length - 1];
        if (!e.isIntersecting) { ribbon.classList.add("p-hold"); return; }
        if (narrow.matches && e.intersectionRatio < 0.98) return;
        ribbon.classList.add("p-run");
        ribbon.classList.remove("p-hold");
      }, { threshold: [0, 0.98] }).observe(ribbon);
    } else if (!reduce) ribbon.classList.add("p-run");
  }

  // 3. The switch. demo.js owns it and flips aria-checked; this only copies that state to the block around it.
  var net = $("net"), cut = $("cut");
  if (net && cut && "MutationObserver" in window) {
    var copy = function () { cut.setAttribute("data-on", net.getAttribute("aria-checked") === "false" ? "false" : "true"); };
    new MutationObserver(copy).observe(net, { attributes: true, attributeFilter: ["aria-checked"] });
    copy();
  }

  // 4. The decode line. Screen readers get the sentence from aria-label; only the letters on screen scramble.
  var dec = $("decode"), decTimer = 0;
  function decode() {
    if (!dec || reduce) return;
    var words = dec.getAttribute("data-text"), glyphs = "#%&@$0123456789ABCDEFXZ<>*+=", n = 0;
    clearInterval(decTimer);
    decTimer = setInterval(function () {
      n += 1;
      var out = "";
      for (var i = 0; i < words.length; i++) out += i < n || words.charAt(i) === " " ? words.charAt(i) : glyphs.charAt(Math.floor(Math.random() * glyphs.length));
      dec.textContent = out;
      if (n >= words.length) clearInterval(decTimer);
    }, 30);
  }
  if (dec) {
    dec.addEventListener("click", decode);
    if (watching) {
      var seen = new IntersectionObserver(function (entries) {
        if (!entries[entries.length - 1].isIntersecting) return;
        seen.disconnect(); // once by itself; after that only on a tap
        decode();
      }, { threshold: 0.6 });
      seen.observe(dec);
    }
  }

  // 5. The device cards: where the pointer is, as two CSS variables on the card
  each(".p-spot", function (card) {
    card.addEventListener("pointermove", function (e) {
      var r = card.getBoundingClientRect();
      card.style.setProperty("--sx", (e.clientX - r.left) + "px");
      card.style.setProperty("--sy", (e.clientY - r.top) + "px");
    });
  });

  // 6. The phones in real depth (pieces 19 and 21). Edge layers stacked behind a phone give it thickness. One loop
  //    eases every turning thing toward where it should be; it only runs where a pointer can hover, and only for
  //    what is in view. On touch screens and with reduced motion nothing turns.
  function edges(holder, n, step, cls) {
    for (var k = 1; k <= n; k++) {
      var e = document.createElement("i");
      e.className = cls;
      e.setAttribute("aria-hidden", "true");
      e.style.transform = "translateZ(" + (-k * step) + "px)";
      holder.insertBefore(e, holder.firstChild);
    }
  }
  var hovers = window.matchMedia && window.matchMedia("(hover: hover) and (pointer: fine)").matches;
  var turns = !reduce && hovers, loops = [];
  function inView(el, state) { // state.seen follows whether el is on screen
    state.seen = true;
    if (watching) new IntersectionObserver(function (entries) { state.seen = entries[entries.length - 1].isIntersecting; }).observe(el);
  }

  // 6a. The demo phone (piece 19). It turns toward the pointer and drifts a little when left alone, but comes flat
  //     and holds still while the pointer is on it or the keyboard is in it, because people tap and type there.
  var depth = $("depth"), slot = $("phone"), body = $("dp-phone"), demo = document.querySelector(".s-demo");
  if (depth && slot && body) {
    edges(slot, 7, 1.5, "p-edge");
    if (turns && demo) {
      var d = { rx: 0, ry: 0, tx: 0, ty: 0, near: false, on: false, keys: false, touch: false, seen: true };
      var MAX_X = 6, MAX_Y = 13; // degrees: enough to show the edge, small enough to keep the screen readable
      depth.classList.add("p-turns");
      inView(depth, d);
      demo.addEventListener("pointermove", function (e) {
        if (e.pointerType === "touch") return;
        var r = slot.getBoundingClientRect();
        var dx = (e.clientX - (r.left + r.width / 2)) / (window.innerWidth / 2);
        var dy = (e.clientY - (r.top + r.height / 2)) / (window.innerHeight / 2);
        d.ty = Math.max(-1, Math.min(1, dx)) * MAX_Y;
        d.tx = Math.max(-1, Math.min(1, dy)) * -MAX_X;
        d.near = true;
        d.touch = false;
      });
      demo.addEventListener("pointerleave", function () { d.near = false; });
      // A laptop with a touch screen: once a finger is used here, stay flat until the mouse moves again
      demo.addEventListener("pointerdown", function (e) { if (e.pointerType !== "mouse") d.touch = true; });
      body.addEventListener("pointerenter", function () { d.on = true; });
      body.addEventListener("pointerleave", function () { d.on = false; });
      body.addEventListener("focusin", function () { d.keys = true; });
      body.addEventListener("focusout", function (e) { d.keys = !!(e.relatedTarget && body.contains(e.relatedTarget)); });
      loops.push(function (now) {
        if (!d.seen) return;
        var tx = d.tx, ty = d.ty;
        if (d.on || d.keys || d.touch) { tx = 0; ty = 0; }
        else if (!d.near) { var t = now / 1000; ty = Math.sin(t * 0.7) * 5; tx = Math.cos(t * 0.5) * 1.5; }
        var nx = d.rx + (tx - d.rx) * 0.09, ny = d.ry + (ty - d.ry) * 0.09;
        if (Math.abs(nx - d.rx) < 0.002 && Math.abs(ny - d.ry) < 0.002) return; // settled: nothing to write
        d.rx = nx; d.ry = ny;
        slot.style.setProperty("--rx", nx.toFixed(2) + "deg");
        slot.style.setProperty("--ry", ny.toFixed(2) + "deg");
        slot.style.setProperty("--gp", (24 - ny * 2.6).toFixed(1) + "%");
        slot.style.setProperty("--go", Math.min(1, 0.3 + Math.abs(ny) / 10).toFixed(2));
      });
    }
  }

  // 6b. The two small phones (piece 21). Their loop is CSS; it is held while they are out of view. Where a pointer
  //     can hover they also lean toward it, and sway a little when left alone.
  var pair = $("pair"), wrap = pair && pair.querySelector(".p-pairwrap");
  if (pair && wrap) {
    each("#pair .p-dev", function (dev) { edges(dev, 5, 1.5, "p-dev-e"); });
    if (watching && !reduce) {
      // Held while out of view. On a phone it also waits until it is fully in view, so it does not start under the
      // first screen while the main button's band is still the only thing moving.
      var small = window.matchMedia("(max-width: 720px)");
      if (small.matches) pair.classList.add("p-hold");
      new IntersectionObserver(function (entries) {
        var e = entries[entries.length - 1];
        if (!e.isIntersecting) { pair.classList.add("p-hold"); return; }
        if (small.matches && e.intersectionRatio < 0.98) return;
        pair.classList.remove("p-hold");
      }, { threshold: [0, 0.98] }).observe(pair);
    }
    if (turns) {
      var q = { rx: 4, ry: 0, tx: 4, ty: 0, near: false, seen: true };
      inView(pair, q);
      pair.addEventListener("pointermove", function (e) {
        if (e.pointerType === "touch") return;
        var r = pair.getBoundingClientRect();
        q.ty = ((e.clientX - r.left) / r.width - 0.5) * 2 * 12;
        q.tx = -((e.clientY - r.top) / r.height - 0.5) * 2 * 8;
        q.near = true;
      });
      pair.addEventListener("pointerleave", function () { q.near = false; });
      loops.push(function (now) {
        if (!q.seen) return;
        var tx = q.tx, ty = q.ty;
        if (!q.near) { var t = now / 1000; ty = Math.sin(t * 0.7) * 7; tx = 4 + Math.cos(t * 0.5) * 2; }
        q.rx += (tx - q.rx) * 0.09; q.ry += (ty - q.ry) * 0.09;
        wrap.style.setProperty("--rx", q.rx.toFixed(2) + "deg");
        wrap.style.setProperty("--ry", q.ry.toFixed(2) + "deg");
        wrap.style.setProperty("--gp", (38 - q.ry * 2.2).toFixed(1) + "%");
      });
    }
  }
  if (loops.length) requestAnimationFrame(function frame(now) {
    for (var i = 0; i < loops.length; i++) loops[i](now);
    requestAnimationFrame(frame);
  });

  // 7. The floating bar
  var island = $("island"), get = $("get");
  if (island && get && watching) {
    var gone = false, under = {}, strip = null;
    var show = function () {
      // Covered: something you can tap is in the strip where the bar lies, and not beside it
      var bar = island.getBoundingClientRect();
      var covered = Object.keys(under).some(function (k) { return under[k] && under[k].left < bar.right && under[k].right > bar.left; });
      var on = gone && !covered;
      island.classList.toggle("p-on", on);
      island.inert = !on;
    };
    new IntersectionObserver(function (entries) {
      var e = entries[entries.length - 1];
      gone = !e.isIntersecting && e.boundingClientRect.bottom <= 0;
      show();
    }).observe(get);
    // What is in the strip at the bottom of the screen: the demo's controls, the device cards, the footer's links
    var watch = function () {
      if (strip) strip.disconnect();
      under = {};
      var h = island.offsetHeight + 32;
      strip = new IntersectionObserver(function (entries) {
        entries.forEach(function (e) { under[e.target.getAttribute("data-strip")] = e.isIntersecting ? e.boundingClientRect : null; });
        show();
      }, { rootMargin: "-" + Math.max(0, window.innerHeight - h) + "px 0px 0px 0px" });
      each(".p-cut, #phone, .s-demo-foot, .s-cards, .s-legal", function (el, i) { el.setAttribute("data-strip", String(i)); strip.observe(el); });
    };
    watch();
    window.addEventListener("resize", watch);
  }
})();
