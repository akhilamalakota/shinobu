// Reads a Shinobu invite from this page's #fragment, in the browser only (spec/FORMAT.md, "Invites"). Nothing is
// sent anywhere: the page's Content-Security-Policy blocks all network requests from scripts (connect-src 'none').
"use strict";

// White space in a name, and what draws nothing in one: control characters, zero-width characters, direction marks,
// variation selectors, fillers and tags. The same two lists as the apps (isSpace and drawsNothing in
// app/src/main/java/it/blackout/mesh/Protocol.kt): keep them in step.
function isSpace(c) {
  return (c >= 0x09 && c <= 0x0D) || c === 0x20 || c === 0x85 || c === 0xA0 || c === 0x1680 || (c >= 0x2000 && c <= 0x200A) ||
    c === 0x2028 || c === 0x2029 || c === 0x202F || c === 0x205F || c === 0x2800 || c === 0x3000;
}
function drawsNothing(c) {
  return !isSpace(c) && (c < 0x20 || (c >= 0x7F && c <= 0x9F) || c === 0xAD || c === 0x34F || c === 0x61C || (c >= 0x115F && c <= 0x1160) ||
    (c >= 0x17B4 && c <= 0x17B5) || (c >= 0x180B && c <= 0x180F) || (c >= 0x200B && c <= 0x200F) || (c >= 0x202A && c <= 0x202E) ||
    (c >= 0x2060 && c <= 0x206F) || c === 0x3164 || (c >= 0xFE00 && c <= 0xFE0F) || c === 0xFEFF || c === 0xFFA0 ||
    (c >= 0xFFF0 && c <= 0xFFFB) || (c >= 0x1BCA0 && c <= 0x1BCA3) || (c >= 0x1D173 && c <= 0x1D17A) || (c >= 0xE0000 && c <= 0xE0FFF));
}

// A group's name from a link, as the apps keep and show it (Invite.cleanName in the same file; spec "Names in a
// link"): compatibility forms become the letters they stand for (NFKC), characters that draw nothing are left out,
// white space becomes single spaces, at most 24 characters, "Group" if nothing is left. So the name on this page
// can't hide a character or run backwards, and it is the name the app will show. Capitals stay.
// The expected results are in spec/test-vectors.txt (kind: group-name, name_hex and shown_hex).
function cleanName(raw) {
  var seen = "";
  Array.from(String(raw).normalize("NFKC")).forEach(function (ch) {
    if (!drawsNothing(ch.codePointAt(0))) seen += ch;
  });
  var out = "", space = false;
  Array.from(seen.normalize("NFKC")).forEach(function (ch) {
    if (isSpace(ch.codePointAt(0))) { space = out !== ""; return; }
    if (space) out += " ";
    space = false;
    out += ch;
  });
  if (out.length > 24) {
    out = out.slice(0, 24);
    var last = out.charCodeAt(23);                    // never half of a character that takes two places
    if (last >= 0xD800 && last <= 0xDBFF) out = out.slice(0, 23);
    out = out.replace(/^ +| +$/g, "");
  }
  return out || "Group";
}

// What the join question in the apps says about the admins a link names (InviteFacts.admins): the same words.
function adminsLine(n) {
  if (n === 0) return "This link names no admins. Anyone who has the code could pose as the group.";
  if (n === 1) return "This link names 1 admin. Only they can let you in.";
  return "This link names " + n + " admins. Only they can let you in.";
}

// Same rules as the apps: items separated by "&", the first "=" splits name and value, "%XX" decoded, "+" kept as is,
// the first occurrence counts, the code needs 8 to 200 characters, the name is cleaned (cleanName). The admins item
// counts only in the apps' form: one to five admins, 32 small hex digits each. Anything else names nobody.
function readInvite(fragment) {
  var items = {};
  fragment.split("&").forEach(function (kv) {
    var i = kv.indexOf("=");
    if (i < 0) return;
    var k = dec(kv.slice(0, i));
    if (!(k in items)) items[k] = dec(kv.slice(i + 1));
  });
  var code = (items.code || "").trim();
  if (code.length < 8 || code.length > 200) return null;
  var admins = /^(?:[0-9a-f]{32}){1,5}$/.test(items.admins || "") ? items.admins : "";
  return { name: cleanName(items.name || ""), code: code, admins: admins };
}

function dec(s) {
  try { return decodeURIComponent(s); } catch (e) { return s; }
}

// Percent-encodes every byte that is not a letter, digit, "-", ".", "_" or "~", exactly like the apps.
function enc(s) {
  var out = "";
  new TextEncoder().encode(s).forEach(function (b) {
    var c = String.fromCharCode(b);
    out += /[A-Za-z0-9\-._~]/.test(c) ? c : "%" + (b < 16 ? "0" : "") + b.toString(16).toUpperCase();
  });
  return out;
}

function show() {
  var invite = readInvite(location.hash.slice(1));
  document.getElementById("ok").hidden = !invite;
  document.getElementById("bad").hidden = !!invite;
  if (!invite) { document.getElementById("title").textContent = "Join the group"; return; }
  // Everything from the link goes onto the page as plain text, never as markup.
  document.getElementById("title").textContent = "Join “" + invite.name + "”";
  document.title = "Join " + invite.name + " on Shinobu";
  // The code and how many admins the link names, to compare with what the person who sent it sees, before joining.
  document.getElementById("code").textContent = invite.code;
  document.getElementById("admins").textContent = adminsLine(invite.admins.length / 32);
  // The app gets the name as it is shown here.
  document.getElementById("open").href = "shinobu://join?name=" + enc(invite.name) + "&code=" + enc(invite.code) + (invite.admins ? "&admins=" + invite.admins : "");
}

document.addEventListener("DOMContentLoaded", function () {
  show();
  window.addEventListener("hashchange", show);
  document.getElementById("copy").addEventListener("click", function () {
    var status = document.getElementById("copied");
    if (!navigator.clipboard) { status.textContent = "Copy this page's address instead."; return; }
    navigator.clipboard.writeText(location.href).then(
      function () { status.textContent = "Invite copied. Paste it in Shinobu under “Join a group”."; },
      function () { status.textContent = "Couldn't copy. Copy this page's address instead."; });
  });
});
