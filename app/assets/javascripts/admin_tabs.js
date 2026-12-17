// Show-page tabs (Admin::TabsHelper#record_tabs). Every tab is a real ?tab= link, so without JS
// a click simply reloads on that tab; this switches in place, keeps the URL in step and adds
// the arrow-key movement the ARIA tabs pattern expects.
document.addEventListener("DOMContentLoaded", () => {
  document.querySelectorAll("[data-record-tabs]").forEach((list) => {
    const tabs = Array.from(list.querySelectorAll("[role='tab']"));
    const root = list.parentElement;
    const panelOf = (tab) => root.querySelector(`[data-tab-panel="${tab.dataset.tab}"]`);

    const select = (tab, { focus = false, push = true } = {}) => {
      tabs.forEach((other) => {
        const on = other === tab;
        other.setAttribute("aria-selected", String(on));
        other.tabIndex = on ? 0 : -1;
        const panel = panelOf(other);
        if (panel) panel.hidden = !on;
      });
      if (focus) tab.focus();
      if (push) {
        const url = new URL(window.location.href);
        url.searchParams.set("tab", tab.dataset.tab);
        window.history.replaceState(null, "", url);
      }
    };

    list.addEventListener("click", (event) => {
      const tab = event.target.closest("[role='tab']");
      if (!tab || event.metaKey || event.ctrlKey || event.shiftKey || event.button !== 0) return;
      event.preventDefault();
      select(tab);
    });

    // The row reads right to left, so ArrowLeft moves to the next tab.
    list.addEventListener("keydown", (event) => {
      const index = tabs.indexOf(document.activeElement);
      if (index < 0) return;
      const rtl = getComputedStyle(list).direction === "rtl";
      const step = { ArrowLeft: rtl ? 1 : -1, ArrowRight: rtl ? -1 : 1 }[event.key];
      let next = null;
      if (step) next = tabs[(index + step + tabs.length) % tabs.length];
      if (event.key === "Home") next = tabs[0];
      if (event.key === "End") next = tabs[tabs.length - 1];
      if (!next) return;
      event.preventDefault();
      select(next, { focus: true });
    });
  });
});
