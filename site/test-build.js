/* The door to the iPhone test build on the download page. The other half is test-build.php on this site.
   The visitor pastes a Solana wallet address. This file sends it to test-build.php, which asks a public Solana node
   whether the address holds some of the coin. For an address that does, the answer carries the invite link of the
   test build (Apple's TestFlight), and this file puts it into the "Open TestFlight" button.
   The link is in no file of this site. It is kept in one variable and in that button, nowhere else: nothing goes
   into local or session storage, and a reload forgets it.
   Nothing is signed and no wallet is asked for anything, so this shows that the address holds the coin and not
   whose address it is. No text here may say more.
   The page's Content-Security-Policy lets it reach this site and nothing else. */
(function () {
  "use strict";
  var $ = function (id) { return document.getElementById(id); };
  var door = $("t-door");
  if (!door || !window.fetch) return;
  var field = $("t-address"), check = $("t-check"), say = $("t-say");

  // A Solana address as it is written, and an invite link as test-build.php gives it out. Anything else is never
  // sent, and never made into a link.
  var ADDRESS = /^[1-9A-HJ-NP-Za-km-z]{32,44}$/;
  var INVITE = /^https:\/\/testflight\.apple\.com\/join\/[A-Za-z0-9]{4,32}$/;
  var NOT_ADDRESS = "That is not a Solana wallet address. It has 32 to 44 letters and digits.";
  var UNAVAILABLE = "The check is not available right now.";
  var NO_LINK = "The test build is not available right now.";
  // What to tell the visitor for each answer of test-build.php other than "holder".
  var SAYS = {
    "not-holder": "This address holds none of the coin.",
    "no-link": NO_LINK,
    "busy": "Too many checks right now. Try again in a minute.",
    "node-error": "The Solana node did not answer. Try again in a minute.",
    "node-busy": "The Solana node is busy. Try again in a minute.",
    "bad-request": NOT_ADDRESS
  };
  var link = "";

  function tell(text, bad) {
    say.textContent = text || "";
    say.classList.toggle("bad", !!bad);
  }
  function unlock(found) {
    link = found;
    var a = $("t-link");
    a.href = link;
    door.hidden = true;
    $("t-open").hidden = false;
    a.focus();
  }
  function run() {
    var address = field.value.trim();
    if (!ADDRESS.test(address)) { tell(NOT_ADDRESS, true); return; }
    check.disabled = true;
    tell("Checking");
    // The address goes in the request's body, not in its address line, so it ends up in no log of addresses.
    fetch("test-build.php", {
      method: "POST", cache: "no-store", headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ address: address })
    }).then(function (r) { return r.json(); }).then(function (a) {
      var state = a && typeof a.state === "string" ? a.state : "";
      if (state === "holder") {
        if (typeof a.testflight === "string" && INVITE.test(a.testflight)) { tell(""); unlock(a.testflight); return; }
        tell(NO_LINK, true);
        return;
      }
      tell(SAYS[state] || UNAVAILABLE, true);
    }, function () { tell(UNAVAILABLE, true); }).then(function () { check.disabled = false; });
  }

  check.addEventListener("click", run);
  field.addEventListener("keydown", function (e) { if (e.key === "Enter") { e.preventDefault(); run(); } });
  field.addEventListener("input", function () { if (say.classList.contains("bad")) tell(""); });

  $("t-copy").addEventListener("click", function () {
    var word = this, rest = word.textContent;
    var done = function (text) {
      word.textContent = text;
      setTimeout(function () { word.textContent = rest; }, 1800);
    };
    var select = function () {         // no clipboard here: show the link and select it, so one keystroke copies it
      var shown = $("t-shown");
      shown.textContent = link;
      shown.hidden = false;
      var r = document.createRange(); r.selectNodeContents(shown);
      var s = window.getSelection(); s.removeAllRanges(); s.addRange(r);
      done("Select and copy");
    };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(link).then(function () { done("Copied"); }, select);
    else select();
  });

  door.hidden = false;                 // the door shows only where this script runs
})();
