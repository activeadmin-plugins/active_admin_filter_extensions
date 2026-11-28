// Plain script with no imports or exports, so the same file runs as a classic script (Sprockets
// on Active Admin 3) and as an ES module (the import map on Active Admin 4).
//
// A None or Present choice in a filter's predicate dropdown has nothing to type, and Active
// Admin does not submit an empty box. So the box of such a predicate holds "1" - what the
// predicate is answered with - and is hidden. Active Admin's own handler renames the box after
// the predicate; this one only fills and hides it, so the order the two run in does not matter.
(function () {
  if (window.ActiveAdminFilterExtensions) { return; }

  var PREDICATE = "option[data-filter-extensions-predicate]";
  var HELD = "data-filter-extensions-held";

  // The box Active Admin renames: the first input after the dropdown. A select widget may sit
  // between the two.
  function boxOf(select) {
    var sibling = select.nextElementSibling;
    while (sibling && !sibling.matches("input")) { sibling = sibling.nextElementSibling; }
    return sibling;
  }

  function syncSelect(select) {
    var box = boxOf(select);
    if (!box) { return; }

    var option = select.options[select.selectedIndex];
    if (option && option.matches(PREDICATE)) {
      box.value = "1";
      box.style.display = "none";
      box.setAttribute(HELD, "");
    } else if (box.hasAttribute(HELD)) {
      box.value = "";
      box.style.display = "";
      box.removeAttribute(HELD);
    }
  }

  function sync(root) {
    var scope = root && root.querySelectorAll ? root : document;
    Array.prototype.forEach.call(scope.querySelectorAll("select"), function (select) {
      if (select.querySelector(PREDICATE)) { syncSelect(select); }
    });
  }

  // Delegated, so a form rendered after this script ran is covered too.
  document.addEventListener("change", function (event) {
    var select = event.target;
    if (select && select.matches && select.matches("select") && select.querySelector(PREDICATE)) {
      syncSelect(select);
    }
  });

  // In the capture phase, ahead of Active Admin's handler that disables the empty fields: a
  // form that arrived without any of the events below is still submitted with its box filled.
  document.addEventListener("submit", function (event) { sync(event.target); }, true);

  // A form restored after a submit, whichever way the page arrived.
  ["DOMContentLoaded", "turbo:load", "turbo:render", "turbo:frame-load", "turbolinks:load"].forEach(function (name) {
    document.addEventListener(name, function () { sync(document); });
  });
  window.addEventListener("pageshow", function () { sync(document); });
  if (document.readyState !== "loading") { sync(document); }

  // For a filters form the application inserts itself: ActiveAdminFilterExtensions.sync(form).
  window.ActiveAdminFilterExtensions = { sync: sync };
})();
