# Default category icons

One 256×256 PNG per seed `icon` key (`doctor.png`, `pharmacy.png`, …), attached by
`Category#attach_default_icon!` (seeds and `bin/rails categories:attach_default_icons`).

Glyphs: [Material Symbols](https://github.com/google/material-design-icons) (rounded, filled),
© Google, Apache License 2.0 — npm `@material-symbols/svg-400` 0.48.2. Every glyph is white (144px)
on a category-specific coloured tile (radius 60) so it remains readable on both light and
dark app backgrounds.

| key | symbol | tile |
|---|---|---|
| doctor | stethoscope | `#2E7D74` |
| pharmacy | pill | `#C94C7A` |
| restaurant | lunch_dining | `#E07A2D` |
| shop | shopping_bag | `#7556C9` |
| craft | construction | `#2777B8` |
| school | backpack | `#6D4CC3` |
| bakery | breakfast_dining | `#D39A22` |
| transport | airport_shuttle | `#148CA8` |
| mosque | mosque | `#3C8C56` |
| sports | trophy | `#D94F5C` |
| services | apartment | `#536D8C` |
| teacher | co_present | `#3F51B5` |

Replacing a file here changes nothing for a category that already has an image:
`attach_default_icon!` skips those on purpose, so dashboard uploads are never overwritten.
