// The download page: one device at a time. The row of chips becomes a set of tabs; the visitor's own device is
// picked first, or the one named after "#" in the address (download.html#mac). The download button of the device
// on show is the one thing on the page with the band of light. Without JavaScript all four devices follow one
// another. (The Copy buttons of the build prompts are in copy.js; the check for the iPhone test build is in
// test-build.js, the one script on this page that sends anything.) This file stores nothing and sends nothing.
(function () {
  "use strict";
  var tabs = document.getElementById("tabs");
  if (!tabs) return;
  var buttons = Array.prototype.slice.call(tabs.querySelectorAll("[data-tab]"));
  var names = buttons.map(function (b) { return b.getAttribute("data-tab"); });
  var panel = function (name) { return document.getElementById(name); };

  var ua = navigator.userAgent || "";
  var platform = (navigator.userAgentData && navigator.userAgentData.platform) || navigator.platform || "";
  var touchMac = /Mac/i.test(platform) && navigator.maxTouchPoints > 1; // an iPad that says it is a Mac
  var mine = /Android/i.test(ua) ? "android"
    : /iPhone|iPad|iPod/i.test(ua) || touchMac ? "iphone"
    : /Win/i.test(platform) || /Windows/i.test(ua) ? "windows"
    : /Mac/i.test(platform) ? "mac"
    : names[0];

  function show(name, focus) {
    if (names.indexOf(name) < 0) name = mine;
    buttons.forEach(function (b) {
      var on = b.getAttribute("data-tab") === name;
      b.setAttribute("aria-selected", String(on));
      b.tabIndex = on ? 0 : -1;
      if (on && focus) b.focus();
      var p = panel(b.getAttribute("data-tab"));
      p.hidden = !on;
      var main = p.querySelector(".p-sheen");
      if (main) main.classList.toggle("p-noband", !on);
    });
  }

  tabs.setAttribute("role", "tablist");
  tabs.setAttribute("aria-label", "Your device");
  buttons.forEach(function (b, i) {
    var name = b.getAttribute("data-tab");
    b.setAttribute("role", "tab");
    b.id = "tab-" + name;
    b.setAttribute("aria-controls", name);
    panel(name).setAttribute("role", "tabpanel");
    panel(name).setAttribute("aria-labelledby", b.id);
    b.addEventListener("click", function () {
      show(name);
      if (history.replaceState) history.replaceState(null, "", "#" + name);
    });
    b.addEventListener("keydown", function (e) { // arrow keys move along the tabs, as tabs should
      var to = e.key === "ArrowRight" ? i + 1 : e.key === "ArrowLeft" ? i - 1 : e.key === "Home" ? 0 : e.key === "End" ? buttons.length - 1 : -1;
      if (to < 0 && e.key !== "ArrowLeft") return;
      e.preventDefault();
      var next = names[(to + names.length) % names.length];
      show(next, true);
      if (history.replaceState) history.replaceState(null, "", "#" + next);
    });
  });
  tabs.hidden = false;
  show(location.hash.slice(1) || mine);
  window.addEventListener("hashchange", function () { show(location.hash.slice(1) || mine); });
})();
