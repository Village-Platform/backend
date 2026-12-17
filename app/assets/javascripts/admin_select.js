// Every <select> on the dashboard becomes a searchable combobox: type to filter, at most
// MAX_SUGGESTIONS matches at a time. A <select multiple> keeps its list open while you pick and
// shows the picks as removable chips (data-placeholder sets its empty prompt). The native <select> stays in the form (hidden) and keeps
// the value, `required` and its change event, so forms, filters and onchange handlers work as
// before; without JS it is simply the plain select. Opt out with data-plain.
(() => {
  const MAX_SUGGESTIONS = 20;
  // The same folding as ArabicText on the server: alef forms, taa marbuta and alef maqsura
  // fold, harakat and tatweel drop, Arabic-Indic digits read as Latin ones.
  const FOLD = { "أ": "ا", "إ": "ا", "آ": "ا", "ٱ": "ا", "ة": "ه", "ى": "ي" };
  const DROP = /[ً-ْـ]/g;
  const fold = (text) =>
    String(text || "")
      .toLowerCase()
      .replace(DROP, "")
      .replace(/[أإآٱةى]/g, (ch) => FOLD[ch])
      .replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
      .replace(/\s+/g, " ")
      .trim();

  const chevron =
    '<svg class="icon" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="16" height="16" fill="none" ' +
    'stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' +
    '<path d="M6 9l6 6 6-6"/></svg>';

  let uid = 0;

  const enhance = (select) => {
    if (select.dataset.combo || select.dataset.plain !== undefined) return;
    if (select.closest("[data-plain]")) return;
    select.dataset.combo = "1";
    const n = ++uid;
    const multi = select.multiple;

    const wrapper = document.createElement("div");
    wrapper.className = multi ? "combo combo-multi" : "combo";
    // Width utilities written for the select (w-40, w-72, w-full) now size the wrapper.
    select.classList.forEach((cls) => {
      if (/^(w-|min-w-|max-w-|flex-|basis-)/.test(cls)) wrapper.classList.add(cls);
    });

    const input = document.createElement("input");
    input.type = "text";
    input.className = "combo-input";
    input.id = select.id ? `${select.id}__combo` : `combo-${n}`;
    input.autocomplete = "off";
    input.spellcheck = false;
    input.setAttribute("role", "combobox");
    input.setAttribute("aria-autocomplete", "list");
    input.setAttribute("aria-expanded", "false");
    input.setAttribute("aria-controls", `combo-${n}-list`);
    if (select.getAttribute("aria-label")) input.setAttribute("aria-label", select.getAttribute("aria-label"));

    // A <label for> pointing at the select now points at the field you type in.
    if (select.id) {
      document.querySelectorAll(`label[for="${CSS.escape(select.id)}"]`).forEach((label) => {
        label.htmlFor = input.id;
      });
    }

    const toggle = document.createElement("span");
    toggle.className = "combo-chevron";
    toggle.innerHTML = chevron;

    const list = document.createElement("ul");
    list.className = "combo-list";
    list.id = `combo-${n}-list`;
    list.setAttribute("role", "listbox");
    list.hidden = true;

    const status = document.createElement("span");
    status.className = "sr-only";
    status.setAttribute("role", "status");
    status.setAttribute("aria-live", "polite");

    // A multiple select types into a box that also holds its chips, so the picks stay in view.
    const chips = document.createElement("div");
    chips.className = "combo-box";
    const field = multi ? chips : input;
    if (multi) {
      list.setAttribute("aria-multiselectable", "true");
      chips.append(input);
      chips.addEventListener("mousedown", (event) => {
        if (event.target === chips) { event.preventDefault(); input.focus(); }
      });
    }

    select.parentNode.insertBefore(wrapper, select);
    wrapper.append(select, field, toggle, status);
    // The list lives on <body> with fixed positioning, so a table's overflow cannot clip it.
    document.body.append(list);
    select.classList.add("combo-native");
    select.tabIndex = -1;
    select.setAttribute("aria-hidden", "true");

    const options = () =>
      Array.from(select.options).map((option) => ({
        option,
        label: option.textContent.trim(),
        group: option.parentElement.tagName === "OPTGROUP" ? option.parentElement.label : "",
        key: fold(`${option.textContent} ${option.parentElement.label || ""}`)
      }));

    const selectedLabel = () => {
      const option = select.options[select.selectedIndex];
      return option && option.value !== "" ? option.textContent.trim() : "";
    };
    const blankLabel = () => {
      const blank = Array.from(select.options).find((option) => option.value === "");
      return blank ? blank.textContent.trim() : "";
    };

    let items = [];
    let active = -1;
    let typed = false;

    const picked = () => Array.from(select.selectedOptions).filter((option) => option.value !== "");

    const drawChips = () => {
      chips.querySelectorAll(".combo-chip").forEach((chip) => chip.remove());
      picked().forEach((option) => {
        const chip = document.createElement("span");
        chip.className = "combo-chip";
        const text = document.createElement("span");
        text.textContent = option.textContent.trim();
        const remove = document.createElement("button");
        remove.type = "button";
        remove.className = "combo-chip-remove";
        remove.setAttribute("aria-label", `إزالة ${option.textContent.trim()}`);
        remove.innerHTML = '<svg class="icon" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="12" height="12" ' +
          'fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M6 6l12 12M18 6L6 18"/></svg>';
        remove.addEventListener("mousedown", (event) => event.preventDefault());
        remove.addEventListener("click", () => toggleOption(option, false));
        chip.append(text, remove);
        chips.insertBefore(chip, input);
      });
    };

    const sync = () => {
      if (multi) {
        if (!typed) input.value = "";
        drawChips();
        input.placeholder = picked().length ? "" : (select.dataset.placeholder || "اختر");
        status.textContent = picked().length ? `${picked().length} محدد` : "";
      } else {
        input.value = selectedLabel();
        input.placeholder = blankLabel() || "اختر";
      }
      input.disabled = select.disabled;
      wrapper.classList.toggle("is-disabled", select.disabled);
    };

    const place = () => {
      const box = field.getBoundingClientRect();
      const below = window.innerHeight - box.bottom;
      const up = below < 240 && box.top > below;
      const width = Math.max(box.width, 224);
      // Right edges line up in RTL, left edges in LTR; never past the viewport.
      const rtl = getComputedStyle(wrapper).direction === "rtl";
      const left = rtl ? box.right - width : box.left;
      list.style.width = `${width}px`;
      list.style.left = `${Math.min(Math.max(left, 8), window.innerWidth - width - 8)}px`;
      list.style.top = up ? "auto" : `${box.bottom + 4}px`;
      list.style.bottom = up ? `${window.innerHeight - box.top + 4}px` : "auto";
      list.style.maxHeight = `${Math.max(Math.min(up ? box.top : below, 360) - 16, 160)}px`;
    };

    const setActive = (index, scroll = true) => {
      const rows = list.querySelectorAll("[role='option']");
      if (!rows.length) return;
      active = (index + rows.length) % rows.length;
      rows.forEach((row, i) => row.setAttribute("aria-selected", String(i === active)));
      input.setAttribute("aria-activedescendant", rows[active].id);
      if (scroll) rows[active].scrollIntoView({ block: "nearest" });
    };

    const render = () => {
      const query = typed ? fold(input.value) : "";
      const all = options().filter(({ option }) => !option.disabled && !option.hidden);
      let matches = all;
      if (query) {
        const starts = [];
        const contains = [];
        all.forEach((item) => {
          const at = item.key.indexOf(query);
          if (at === 0 || item.key.includes(` ${query}`)) starts.push(item);
          else if (at > 0) contains.push(item);
        });
        matches = starts.concat(contains);
      }
      items = matches.slice(0, MAX_SUGGESTIONS);
      list.replaceChildren();

      if (!items.length) {
        const empty = document.createElement("li");
        empty.className = "combo-empty";
        empty.textContent = "لا توجد نتائج مطابقة";
        list.append(empty);
        status.textContent = "لا توجد نتائج";
      }
      items.forEach((item, i) => {
        const row = document.createElement("li");
        row.id = `combo-${n}-opt-${i}`;
        row.className = "combo-option";
        row.setAttribute("role", "option");
        row.setAttribute("aria-selected", "false");
        if (item.option.selected && item.option.value !== "") row.classList.add("is-current");
        if (multi) row.setAttribute("aria-checked", String(item.option.selected));
        if (item.option.value === "") row.classList.add("is-blank");
        const label = document.createElement("span");
        label.textContent = item.label;
        row.append(label);
        if (item.group) {
          const group = document.createElement("small");
          group.textContent = item.group;
          row.append(group);
        }
        row.addEventListener("mousedown", (event) => event.preventDefault());
        row.addEventListener("click", () => choose(item.option));
        list.append(row);
      });
      if (matches.length > items.length) {
        const more = document.createElement("li");
        more.className = "combo-more";
        more.textContent = `أول ${MAX_SUGGESTIONS} من ${matches.length}، اكتب لتضييق النتائج`;
        list.append(more);
      }
      if (items.length) status.textContent = `${matches.length} نتيجة`;

      const current = multi ? -1 : items.findIndex((item) => item.option.selected);
      active = -1;
      input.removeAttribute("aria-activedescendant");
      if (query) setActive(0, false);
      else if (current >= 0) setActive(current);
    };

    const open = () => {
      if (select.disabled) return;
      render();
      list.hidden = false;
      input.setAttribute("aria-expanded", "true");
      wrapper.classList.add("is-open");
      place();
    };

    const close = () => {
      list.hidden = true;
      input.setAttribute("aria-expanded", "false");
      input.removeAttribute("aria-activedescendant");
      wrapper.classList.remove("is-open");
      typed = false;
      active = -1;
      sync();
    };

    // Multiple: a pick toggles, the list stays open and the query clears for the next one.
    const toggleOption = (option, on = !option.selected) => {
      option.selected = on;
      select.dispatchEvent(new Event("input", { bubbles: true }));
      select.dispatchEvent(new Event("change", { bubbles: true }));
      typed = false;
      input.value = "";
      sync();
      if (!list.hidden) { render(); place(); }
    };

    const choose = (option) => {
      if (multi) { toggleOption(option); return; }
      const changed = select.value !== option.value;
      select.value = option.value;
      close();
      if (changed) {
        select.dispatchEvent(new Event("input", { bubbles: true }));
        select.dispatchEvent(new Event("change", { bubbles: true }));
      }
    };

    input.addEventListener("focus", () => {
      input.select();
      open();
      wrapper.classList.add("is-focused");
    });
    input.addEventListener("click", () => { if (list.hidden) open(); });
    toggle.addEventListener("mousedown", (event) => {
      event.preventDefault();
      if (list.hidden) input.focus(); else close();
    });
    input.addEventListener("input", () => {
      typed = true;
      if (list.hidden) open(); else render();
    });
    input.addEventListener("blur", () => {
      wrapper.classList.remove("is-focused");
      close();
    });
    input.addEventListener("keydown", (event) => {
      if (event.key === "ArrowDown" || event.key === "ArrowUp") {
        event.preventDefault();
        if (list.hidden) { open(); return; }
        setActive(active + (event.key === "ArrowDown" ? 1 : -1));
      } else if (event.key === "Enter") {
        if (list.hidden) return; // a closed list lets Enter submit the form, as a select would
        event.preventDefault();
        if (active >= 0 && items[active]) choose(items[active].option);
      } else if (event.key === "Escape" && !list.hidden) {
        event.preventDefault();
        close();
      } else if (event.key === "Backspace" && multi && input.value === "" && picked().length) {
        toggleOption(picked()[picked().length - 1], false);
      } else if (event.key === "Tab" && typed && active >= 0 && items[active] && !multi) {
        choose(items[active].option);
      }
    });

    // Changes made elsewhere (form reset, another script) show in the field.
    select.addEventListener("change", sync);
    select.form?.addEventListener("reset", () => setTimeout(sync));
    // A required select left empty: the browser's message points at the field you type in.
    select.addEventListener("invalid", () => input.focus());
    new MutationObserver(sync).observe(select, { attributes: true, attributeFilter: [ "disabled" ] });

    window.addEventListener("resize", () => { if (!list.hidden) place(); });
    document.addEventListener("scroll", () => { if (!list.hidden) place(); }, true);

    sync();
  };

  const scan = (root) => {
    if (root.matches?.("select")) enhance(root);
    root.querySelectorAll?.("select").forEach(enhance);
  };

  document.addEventListener("DOMContentLoaded", () => {
    scan(document);
    new MutationObserver((records) => {
      records.forEach((record) => record.addedNodes.forEach((node) => { if (node.nodeType === 1) scan(node); }));
    }).observe(document.body, { childList: true, subtree: true });
  });
})();
