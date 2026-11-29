/* The holder check, the browser's half. The other half is holder.php on this site.
   It finds a Solana wallet in the browser, asks it for its address, has it sign a short message, and sends the
   address, the message and the signature to holder.php, which answers with one word.
   Every message names this site and carries a number the site gave out a moment before, so it fits here only and
   works once.
   Shared by the pages that open something for holders (the coin page and the dark room) and by the holders' notes
   (notes.js), so the check is written once. It draws nothing: each page shows the steps its own way.
   Nothing is stored except one mark in this tab's session storage, so a passed check is not asked again until the tab
   is closed. That mark is a convenience, not the lock: holder.php is the check. */
(function () {
  "use strict";
  var MARK = "dp-room";

  function wallets() {
    var out = [];
    var add = function (name, p) {
      if (p && typeof p.connect === "function" && out.every(function (w) { return w.p !== p; })) out.push({ name: name, p: p });
    };
    add("Phantom", window.phantom && window.phantom.solana);
    add("Solflare", window.solflare);
    add("Backpack", window.backpack && window.backpack.solana);
    add("Your wallet", window.solana);
    return out;
  }
  function base64(bytes) {
    var s = "";
    for (var i = 0; i < bytes.length; i++) s += String.fromCharCode(bytes[i]);
    return btoa(s);
  }
  // What to tell the visitor for each answer of holder.php other than "holder".
  var SAYS = {
    "not-holder": "This wallet holds none of the coin.",
    "node-error": "The Solana node did not answer. Try again in a minute.",
    "node-busy": "The Solana node is busy. Try again in a minute.",
    "stale": "That took too long. Sign again.",
    "bad-signature": "The signature did not check out. Sign again.",
    "bad-message": "The signature did not check out. Sign again.",
    "bad-request": "The signature did not check out. Sign again.",
    "busy": "Too many checks right now. Try again in a minute."
  };
  // The dark room's and the coin page's message ends with this sentence; holder.php expects it to the letter.
  var LAST = "Signing this proves the wallet is yours. It is not a transaction and costs nothing.";

  window.dpHolder = {
    noWallet: "No Solana wallet found in this browser. On a computer, add Phantom or Solflare. On a phone, open this page inside your wallet app's own browser.",
    refused: "The wallet did not connect. Try again.",
    unsigned: "The message was not signed.",

    // The first Solana wallet this browser offers, as { name, p }, or null.
    wallet: function () {
      var found = wallets();
      return found.length ? found[0] : null;
    },

    // Asks the wallet for its address. Rejects when the wallet says no or gives no address.
    connect: function (w) {
      return Promise.resolve().then(function () { return w.p.connect(); }).then(function (res) {
        var key = (res && res.publicKey) || w.p.publicKey;
        var address = key ? key.toString() : "";
        if (!/^[1-9A-HJ-NP-Za-km-z]{32,44}$/.test(address)) throw new Error("no address");
        return address;
      });
    },

    // Has the wallet sign a text of ours. Gives the signature in base64. Rejects when it was not signed.
    sign: function (w, message) {
      return Promise.resolve().then(function () {
        return w.p.signMessage(new TextEncoder().encode(message), "utf8");
      }).then(function (out) {
        var sig = out && out.signature ? out.signature : out;
        if (!sig || sig.length !== 64) throw new Error("unsigned");
        return base64(sig);
      });
    },

    // Writes a message the way holder.php and notes.php expect it and has the wallet sign it: the title, the wallet,
    // the time, this site, a number the site gives out for one use, then what is asked (rest). Keep the lines in
    // step with check_signed in holder-lib.php.
    // Gives { state: "ok", message, signature }, or another state when it did not get that far: "busy" or
    // "unavailable" when the site gave no number, "unsigned" when the wallet did not sign.
    signed: function (w, title, address, rest) {
      return fetch("holder.php?challenge", { cache: "no-store" }).then(function (r) { return r.json(); }).then(function (a) {
        if (!a || a.state !== "ok" || typeof a.number !== "string") return { state: a && a.state === "busy" ? "busy" : "unavailable" };
        // The site's own time, which came with the number: this computer's clock may be wrong.
        var time = typeof a.time === "string" ? a.time : new Date().toISOString();
        var message = title + "\nWallet: " + address + "\nTime: " + time +
          "\nSite: " + location.hostname + "\nNumber: " + a.number + "\n" + rest;
        return window.dpHolder.sign(w, message).then(function (signature) {
          return { state: "ok", message: message, signature: signature };
        }, function () { return { state: "unsigned" }; });
      }, function () { return { state: "unavailable" }; });
    },

    // Has the wallet sign the message, then asks holder.php. Gives the answer's one word: "holder", "not-holder" and
    // so on, or "unavailable" when the site can't be reached. Rejects when the message was not signed. onSigned is
    // called between the two steps, so the page can say that it is checking.
    prove: function (w, address, onSigned) {
      return window.dpHolder.signed(w, "Shinobu dark room", address, LAST).then(function (s) {
        if (s.state === "unsigned") throw new Error("unsigned");
        if (s.state !== "ok") return s.state;
        if (onSigned) onSigned();
        return fetch("holder.php", {
          method: "POST", cache: "no-store", headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ address: address, message: s.message, signature: s.signature })
        }).then(function (r) { return r.json(); }).then(function (a) {
          return (a && typeof a.state === "string") ? a.state : "unavailable";
        }, function () { return "unavailable"; });
      });
    },

    says: function (state) { return SAYS[state] || "The holder check is not available right now."; },
    remember: function () { try { sessionStorage.setItem(MARK, "1"); } catch (e) { /* private window: ask again next time */ } },
    remembered: function () { try { return sessionStorage.getItem(MARK) === "1"; } catch (e) { return false; } }
  };
})();
