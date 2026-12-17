module Admin
  # Small inline SVG icon set (stroke icons, 24x24), so the dashboard needs no icon font or JS.
  module IconsHelper
    ICONS = {
      home: '<path d="M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z"/>',
      firms: '<path d="M3 10l2-6h14l2 6"/><path d="M3 10h18M4 10v10h16V10"/><path d="M10 20v-5h4v5"/>',
      categories: '<rect x="4" y="4" width="7" height="7" rx="1.5"/><rect x="13" y="4" width="7" height="7" rx="1.5"/><rect x="4" y="13" width="7" height="7" rx="1.5"/><rect x="13" y="13" width="7" height="7" rx="1.5"/>',
      articles: '<rect x="4" y="4" width="16" height="16" rx="2"/><path d="M8 9h8M8 13h8M8 17h5"/>',
      users: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.8-3.6 3.4-5.5 6.5-5.5s5.7 1.9 6.5 5.5"/><circle cx="17" cy="9" r="2.5"/><path d="M16.5 14.6c2.4.2 4.2 1.8 5 4.4"/>',
      devices: '<rect x="6" y="3" width="12" height="18" rx="2"/><path d="M10 6h4M11 18h2"/>',
      logout: '<path d="M14 4h5a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-5"/><path d="M9 16l-4-4 4-4M5 12h10"/>',
      menu: '<path d="M4 6h16M4 12h16M4 18h16"/>',
      more: '<circle cx="12" cy="5" r="1.4"/><circle cx="12" cy="12" r="1.4"/><circle cx="12" cy="19" r="1.4"/>',
      search: '<circle cx="11" cy="11" r="7"/><path d="M16.5 16.5L21 21"/>',
      plus: '<path d="M12 5v14M5 12h14"/>',
      flag: '<path d="M5 21V4"/><path d="M5 4h12l-2.5 4.5L17 13H5"/>',
      sliders: '<path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12"/><circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/>',
      clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
      sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M19.1 4.9l-1.4 1.4M6.3 17.7l-1.4 1.4"/>',
      moon: '<path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z"/>',
      check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
      alert: '<path d="M12 4l9 16H3z"/><path d="M12 10v4M12 17h.01"/>',
      close: '<path d="M6 6l12 12M18 6L6 18"/>',
      bell: '<path d="M6 16v-5a6 6 0 1 1 12 0v5l2 2H4z"/><path d="M10 20a2 2 0 0 0 4 0"/>',
      eye: '<path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/>',
      edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/>',
      trash: '<path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/>',
      market: '<path d="M6 8h12l-1 12H7L6 8z"/><path d="M9 8V6a3 3 0 0 1 6 0v2"/>',
      image: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 17l-5-5-9 8"/>',
      # Back in a right-to-left page points right, toward where the reader came from.
      arrow_back: '<path d="M5 12h14M13 6l6 6-6 6"/>',
      restore: '<path d="M3 12a9 9 0 1 0 9-9 9.75 9.75 0 0 0-6.74 2.74L3 8"/><path d="M3 3v5h5"/>',
      filter: '<polygon points="22 3 2 3 10 12.46 10 19 14 21 14 12.46 22 3"/>',
      phone: '<path d="M5 4h4l2 5-2.5 1.5a11 11 0 0 0 5 5L15 13l5 2v4a1 1 0 0 1-1 1A16 16 0 0 1 4 5a1 1 0 0 1 1-1z"/>',
      map: '<path d="M12 21s-7-6.2-7-11.5A7 7 0 0 1 19 9.5C19 14.8 12 21 12 21z"/><circle cx="12" cy="9.5" r="2.5"/>'
    }.freeze

    def icon(name, size: 20, css: nil)
      paths = ICONS.fetch(name.to_sym)
      tag.svg(paths.html_safe, xmlns: "http://www.w3.org/2000/svg", viewBox: "0 0 24 24", width: size, height: size,
              fill: "none", stroke: "currentColor", "stroke-width": 1.8, "stroke-linecap": "round",
              "stroke-linejoin": "round", class: [ "icon", css ], "aria-hidden": true)
    end
  end
end
