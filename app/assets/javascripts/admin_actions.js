// Row action menus and bulk selection on the dashboard's index tables. Both work without this
// file: a menu opens in place (clipped by a scrolling table at worst), and bulk buttons stay
// enabled, with the server answering "nothing selected".
(function () {
  var GAP = 4;
  var EDGE = 8;

  function openMenus() {
    return document.querySelectorAll("[data-row-menu][open]");
  }
  function closeMenus(except) {
    openMenus().forEach(function (menu) { if (menu !== except) menu.open = false; });
  }

  // Tables scroll sideways (.tbl), which would clip an absolutely placed menu, so an open menu
  // is pinned to the viewport next to its button, flipped above when there is no room below.
  function place(menu) {
    var list = menu.querySelector(".row-menu-list");
    var anchor = menu.querySelector("summary").getBoundingClientRect();
    list.style.position = "fixed";
    list.style.insetInlineEnd = "auto";
    var width = list.offsetWidth;
    var height = list.offsetHeight;
    var rtl = getComputedStyle(menu).direction === "rtl";
    var left = rtl ? anchor.left : anchor.right - width;
    left = Math.max(EDGE, Math.min(left, window.innerWidth - width - EDGE));
    var top = anchor.bottom + GAP;
    if (top + height > window.innerHeight - EDGE) top = Math.max(EDGE, anchor.top - GAP - height);
    list.style.left = left + "px";
    list.style.top = top + "px";
  }

  // <details> "toggle" does not bubble; a capturing listener still sees it.
  document.addEventListener("toggle", function (event) {
    var menu = event.target;
    if (!menu.matches || !menu.matches("[data-row-menu]") || !menu.open) return;
    closeMenus(menu);
    place(menu);
  }, true);
  document.addEventListener("click", function (event) {
    openMenus().forEach(function (menu) { if (!menu.contains(event.target)) menu.open = false; });
  });
  document.addEventListener("keydown", function (event) {
    if (event.key !== "Escape") return;
    openMenus().forEach(function (menu) {
      menu.open = false;
      menu.querySelector("summary").focus();
    });
  });
  // A pinned menu would drift from its row on scroll or resize; closing it is simpler.
  window.addEventListener("scroll", function () { closeMenus(null); }, true);
  window.addEventListener("resize", function () { closeMenus(null); });

  // Bulk selection: keeps the bar's count, its buttons and the header checkbox in step with
  // the row checkboxes of the same form.
  function sync(formId) {
    var items = document.querySelectorAll('[data-bulk-item="' + formId + '"]');
    var checked = Array.prototype.filter.call(items, function (item) { return item.checked; }).length;
    var bar = document.getElementById(formId);
    if (bar) {
      bar.querySelector("[data-bulk-count]").textContent = checked;
      bar.classList.toggle("is-idle", checked === 0);
      bar.querySelectorAll("[data-bulk-action]").forEach(function (button) {
        button.disabled = checked === 0;
        button.dataset.confirmDetail = "عدد العناصر المحددة: " + checked;
      });
    }
    var all = document.querySelector('[data-bulk-all="' + formId + '"]');
    if (all) {
      all.checked = checked > 0 && checked === items.length;
      all.indeterminate = checked > 0 && checked < items.length;
    }
  }
  document.addEventListener("change", function (event) {
    var box = event.target;
    if (box.dataset.bulkAll) {
      document.querySelectorAll('[data-bulk-item="' + box.dataset.bulkAll + '"]')
        .forEach(function (item) { item.checked = box.checked; });
      sync(box.dataset.bulkAll);
    } else if (box.dataset.bulkItem) {
      sync(box.dataset.bulkItem);
    }
  });
  // Also on back/forward, when the browser restores the checkboxes from its page cache.
  function syncAll() {
    document.querySelectorAll("[data-bulk-bar]").forEach(function (bar) { sync(bar.id); });
  }
  syncAll();
  window.addEventListener("pageshow", syncAll);
})();
