// Copy buttons, for any page. Two kinds:
//   data-copy="id"   copies the text of the element with that id, exactly as written (the build prompts);
//   data-ca="…"      copies that value (the coin's contract address); the button shows it in full or shortened.
// The word on the button (the element marked data-copy-word, or the button itself) says "Copied" for a moment.
// Where the browser gives no clipboard, the text is selected instead, so one keystroke copies it.
// Nothing is stored and nothing is sent.
(function () {
  "use strict";
  function wire(button, text, show) {
    var word = button.querySelector("[data-copy-word]") || button;
    var rest = word.textContent;
    button.addEventListener("click", function () {
      var done = function (ok) {
        word.textContent = ok ? "Copied" : "Select and copy";
        button.classList.toggle("ok", ok);
        setTimeout(function () { word.textContent = rest; button.classList.remove("ok"); }, 1800);
      };
      var select = function () {
        button.classList.add("all"); // a shortened address is shown in full, so the selection is the whole of it
        var r = document.createRange(); r.selectNodeContents(show);
        var s = window.getSelection(); s.removeAllRanges(); s.addRange(r);
        done(false);
      };
      if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text()).then(function () { done(true); }, select);
      else select();
    });
  }
  Array.prototype.forEach.call(document.querySelectorAll("[data-copy]"), function (b) {
    var el = document.getElementById(b.getAttribute("data-copy"));
    if (el) wire(b, function () { return el.textContent; }, el);
  });
  Array.prototype.forEach.call(document.querySelectorAll("[data-ca]"), function (b) {
    wire(b, function () { return b.getAttribute("data-ca"); }, b.querySelector(".s-ca-full") || b);
  });
})();
