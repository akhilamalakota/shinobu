/* The holders' notes on the coin page: one short line per wallet that holds the coin, kept by notes.php on this site
   and shown to everyone, each with a tag in place of the wallet's address.
   Reading needs nothing. Leaving a note, or taking one's own away, needs a Solana wallet: the wallet signs a short
   message, and notes.php checks the signature, the note and the wallet before it keeps anything. The wallet and the
   signing come from holder.js. Where notes.php says so, a note shows only after a moderator approved it.
   A moderator opens this page with #moderate at the end of its address and signs with a wallet notes.php knows.
   Every note is put on the page as plain text, never as markup. */
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var H = window.dpHolder;
  var list = $("notes"), box = $("note"), btn = $("b-note"), gone = $("b-unnote"), left = $("note-left"), status = $("say-note");
  var LONGEST = 120, closed = false, busy = false;
  var NOTE = "Shinobu holders' note", MODERATES = "Shinobu notes moderation";   // first lines notes.php expects
  // What to tell the visitor for each answer that holder.js has no words for.
  var SAYS = {
    "too-long": "That is over " + LONGEST + " characters.",
    "no-links": "No links, names or addresses in a note.",
    "offensive": "That note has a word this page doesn't show.",
    "bad-note": "Use plain text on one line.",
    "blocked": "This wallet can't leave notes.",
    "full": "The wall is full.",
    "waiting-full": "Too many notes are waiting for approval. Try again later.",
    "store-error": "The note could not be saved. Try again later.",
    "none": "This wallet has no note here.",
    "not-moderator": "This wallet is not a moderator.",
    "other-site": "The notes are not available right now.",
    "unavailable": "The notes are not available right now."
  };
  function words(state) {
    return state === "no-wallet" ? H.noWallet : state === "refused" ? H.refused : state === "unsigned" ? H.unsigned : SAYS[state] || H.says(state);
  }

  function tell(node, text, bad) {
    node.textContent = text || "";
    node.classList.toggle("bad", !!bad);
  }
  function say(text, bad) { tell(status, text, bad); }
  function tidy(text) { return text.replace(/\s+/g, " ").trim(); }
  function count(text) { return Array.from(text).length; }       // characters, as notes.php counts them
  function when(seconds) {
    return new Date(seconds * 1000).toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" });
  }
  function el(tag, cls, text) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined) n.textContent = text;
    return n;
  }

  /* ---- A signed message to notes.php. Gives its answer, or a state of our own when it never got there. ---- */
  function send(title, last, waiting) {
    var wallet = H.wallet();
    if (!wallet) return Promise.resolve({ state: "no-wallet" });
    waiting("Waiting for " + wallet.name);
    return H.connect(wallet).then(function (address) {
      // holder.js writes the message (title, wallet, time, this site, a number for one use); what is asked is its
      // last line.
      return H.signed(wallet, title, address, last + "\n").then(function (s) {
        if (s.state !== "ok") return { state: s.state };
        waiting("Checking");
        return fetch("notes.php", {
          method: "POST", cache: "no-store", headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ address: address, message: s.message, signature: s.signature })
        }).then(function (r) { return r.json(); }).then(function (a) {
          return (a && typeof a.state === "string") ? a : { state: "unavailable" };
        }, function () { return { state: "unavailable" }; });
      });
    }, function () { return { state: "refused" }; });
  }

  /* ---- Reading ---- */
  function row(r) {
    var li = el("li", "c-note");
    li.appendChild(el("p", "", String(r.n)));
    li.appendChild(el("span", "label", "#" + String(r.i) + " · " + when(Number(r.t))));   // the tag stands for the wallet
    return li;
  }
  function show(rows) {
    list.textContent = "";
    if (!rows.length) { list.appendChild(el("li", "c-quiet", "No notes yet.")); return; }
    rows.forEach(function (r) { list.appendChild(row(r)); });
  }
  function load() {
    return fetch("notes.php", { cache: "no-store" }).then(function (r) { return r.json(); }).then(function (a) {
      if (!a || !Array.isArray(a.notes)) throw new Error("no notes");
      show(a.notes);
      $("note-waits").hidden = !a.approval;
      closed = a.store !== "ready";                  // the site can't keep a note right now: say so before anyone signs
      if (closed) say("Notes can't be left right now.", true);
      measure();
    }).catch(function () {
      list.textContent = "";
      list.appendChild(el("li", "c-quiet", SAYS.unavailable));
      closed = true;
      measure();
    });
  }

  /* ---- Writing, and taking one's own note away ---- */
  function measure() {
    var n = count(tidy(box.value));
    left.textContent = (LONGEST - n) + " left";
    left.classList.toggle("bad", n > LONGEST);
    box.disabled = closed || busy;
    btn.disabled = closed || busy || n < 1 || n > LONGEST;
    gone.disabled = closed || busy;
  }
  function during(work) {
    busy = true; measure();
    var done = function () { busy = false; measure(); };
    return work().then(done, done);
  }
  box.addEventListener("input", function () { say(""); measure(); });
  box.addEventListener("keydown", function (e) { if (e.key === "Enter" && !e.isComposing && !btn.disabled) { e.preventDefault(); btn.click(); } });
  btn.addEventListener("click", function () {
    var note = tidy(box.value);
    if (!note) return;
    during(function () {
      return send(NOTE, "Note: " + note, say).then(function (a) {
        if (a.state !== "saved") { say(words(a.state), true); return; }
        box.value = "";
        say(a.shown ? "Your note is on the page." : "Your note is saved. It shows once it is approved.");
        return load();
      });
    });
  });
  gone.addEventListener("click", function () {
    during(function () {
      return send(NOTE, "Remove: my note", say).then(function (a) {
        if (a.state !== "removed") { say(words(a.state), a.state !== "none"); return; }
        say("Your note is gone.");
        return load();
      });
    });
  });

  /* ---- A moderator: every note, with the ones that wait; approve or hide by signing ---- */
  if (location.hash === "#moderate") {
    var mlist = $("mod-list"), mstatus = $("say-mod"), all = $("b-mod-all");
    var msay = function (text, bad) { tell(mstatus, text, bad); };
    var chip = function (text, what) {
      var b = el("button", "p-b p-chip", text);
      b.type = "button";
      b.addEventListener("click", function () { act(what); });
      return b;
    };
    var mshow = function (rows) {
      // An approval names the note's tag and the mark of the version shown here: notes.php approves that version
      // only, at most 25 in one message. A note written again in the meantime has another mark and keeps waiting.
      var waiting = rows.filter(function (r) { return !r.ok; }).map(function (r) { return r.i + "." + r.v; }).slice(0, 25);
      mlist.textContent = "";
      rows.forEach(function (r) {
        var li = row(r), acts = el("div", "s-acts");
        li.lastChild.textContent += r.ok ? " · shown" : " · waiting";
        if (!r.ok) acts.appendChild(chip("Approve", "approve " + r.i + "." + r.v));
        acts.appendChild(chip("Hide", "hide " + r.i));
        li.appendChild(acts);
        mlist.appendChild(li);
      });
      all.hidden = !waiting.length;
      all.textContent = rows.filter(function (r) { return !r.ok; }).length > waiting.length ? "Approve the first " + waiting.length + " waiting" : "Approve all waiting";
      all.onclick = function () { act("approve " + waiting.join(" ")); };
      return rows.length ? rows.length + " notes, " + waiting.length + " waiting." : "No notes.";
    };
    var act = function (what) {
      send(MODERATES, "Do: " + what, msay).then(function (a) {
        if (a.state !== "ok" || !Array.isArray(a.notes)) { msay(words(a.state), true); return; }
        var count = mshow(a.notes);
        // A note rewritten after this list was read is not approved: say so, with the new text now in the list.
        if (a.changed) msay(a.changed + (a.changed === 1 ? " note was" : " notes were") + " written again in the meantime and not approved. Read again. " + count, true);
        else msay(count);
        return load();
      });
    };
    $("mod").hidden = false;
    $("b-mod").addEventListener("click", function () { act("list"); });
  }

  measure();
  load();
})();
