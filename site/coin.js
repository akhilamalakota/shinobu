/* The coin page: two steps (wallet, proof), then the holders' area opens.
   The wallet, the signed message and the question to holder.php are in holder.js, shared with the dark room. This
   file only shows the steps and opens the area: every entry of the list that names a page in data-open gets an Open
   button. The page's Content-Security-Policy lets it reach this site and nothing else. */
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var H = window.dpHolder;
  var LOCAL = location.hostname === "localhost" || location.hostname === "127.0.0.1";

  /* ---- The steps, as on the dark room page ---- */
  var ORDER = ["c-wallet", "c-proof"];
  function step(id, on) {
    var li = $(id);
    li.setAttribute("data-on", on);
    li.querySelector(".gate-body").hidden = on !== "now";
  }
  function openFrom(id) {              // everything before this step is done, this one is open, the rest wait
    var at = ORDER.indexOf(id);
    ORDER.forEach(function (s, i) { step(s, i < at ? "done" : i === at ? "now" : "wait"); });
  }
  function say(id, text, bad) {
    var p = $(id);
    p.textContent = text || "";
    p.classList.toggle("bad", !!bad);
  }

  /* ---- The holders' area ---- */
  var open = false;
  function unlock() {
    if (open) return;
    open = true;
    ORDER.forEach(function (s) { step(s, "done"); });
    $("pass").hidden = false;
    Array.prototype.forEach.call(document.querySelectorAll("#area [data-open]"), function (li) {
      var a = document.createElement("a");
      a.className = "p-b p-chip";
      a.href = li.getAttribute("data-open");
      a.textContent = "Open";
      a.setAttribute("aria-label", "Open " + li.querySelector("h3").textContent);
      li.replaceChild(a, li.querySelector(".c-state"));
      li.classList.add("c-open");
    });
  }

  /* ---- 1. The wallet ---- */
  var wallet = null, address = "";
  $("b-connect").addEventListener("click", function () {
    var btn = this;
    wallet = H.wallet();
    if (!wallet) { say("say-wallet", H.noWallet, true); return; }
    btn.disabled = true;
    say("say-wallet", "Waiting for " + wallet.name);
    H.connect(wallet).then(function (found) {
      address = found;
      say("say-wallet", "");
      openFrom("c-proof");
    }).catch(function () {
      say("say-wallet", H.refused, true);
    }).then(function () { btn.disabled = false; });
  });

  /* ---- 2. The proof: a signed message, checked by holder.php on this site ---- */
  $("b-sign").addEventListener("click", function () {
    var btn = this;
    btn.disabled = true;
    say("say-proof", "Waiting for your wallet");
    H.prove(wallet, address, function () { say("say-proof", "Checking"); }).then(function (state) {
      if (state === "holder") { say("say-proof", ""); H.remember(); unlock(); return; }
      say("say-proof", H.says(state), true);
    }).catch(function () {
      say("say-proof", H.unsigned, true);
    }).then(function () { btn.disabled = false; });
  });

  if (H.remembered()) unlock();        // the check passed earlier in this tab, here or in the dark room
  if (LOCAL) {                         // on the developer's own machine only: see the open area without a wallet
    var skip = document.createElement("button");
    skip.className = "button";
    skip.type = "button";
    skip.textContent = "Skip the check (local preview)";
    skip.addEventListener("click", unlock);
    $("b-connect").parentNode.appendChild(skip);
  }
})();
