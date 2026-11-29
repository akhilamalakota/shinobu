// Old addresses of the home page. Posts and films made before the site was split into pages point at parts of the
// old one-page site (shinobu.app/#install and the like). Those parts live elsewhere now, so such an address is
// sent on to where its content is. This runs before the page is drawn and changes nothing for any other address.
// "#chapters" (What it does) has no page of its own: it stays on the home page, at the top.
(function () {
  "use strict";
  var to = {
    "#install": "download.html",   // the test builds and the build it yourself steps
    "#online": "travels.html",     // how it travels, with internet
    "#offline": "travels.html",    // how it travels, without
    "#how": "travels.html",        // how it works
    "#questions": "questions.html",
    "#stage": "#demo"              // the phone demo kept its place on the home page, under a new name
  };
  var go = to[location.hash];
  if (go) location.replace(go);
})();
