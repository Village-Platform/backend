# Verified badges, category firm ads, Home banners

Approved 2026-12-17. Backend and Android.

## Why

Make trusted people and places stand out, and show the two kinds of ads the dashboard already
manages (main banners, firm ads), which no app shows yet.

## Decisions

1. **Verified people** (exists: `users.verified`, super admins only). Dashboard: a one-click
   verify / unverify button on the user page, beside the existing checkbox. App: a gold verified
   icon (accessibility label «موثّق») replaces the «موثّق» text badge everywhere a person shows.
2. **Verified places.** New `firms.verified` (boolean, default false), super admins only: firm form
   checkbox, badge and filter in the firm list, one-click button on the firm page. `verified` in
   FirmSerializer and FirmAdvertisementSerializer (additive). App: a green verified icon beside a
   firm's name on its page, in lists and cards.
3. **Firm ads in their category.** When a firm list is narrowed to categories (`category_id`, the
   nested category route or `f[category_id_in]`) and has no explicit sort, firms with an active ad
   come first (ad position), then the rest as before; those firms carry `advertised: true`
   (false everywhere else). App: a «إعلان» tag on those rows. Old apps get the same order, untagged.
   Dashboard firm-ads screens are rewritten in Egyptian Arabic.
4. **Main banners.** Dashboard renames «بانرات الرئيسية» / «بانر» to «الإعلانات الرئيسية» /
   «إعلان». `destination` is blank, an http(s) link, or `firm:ID` / `article:ID` / `listing:ID` /
   `category:ID` (validated, explained in the form). App: an auto-sliding image carousel at the top
   of Home; a tap opens the link or the screen; an unknown destination is not tappable; hidden
   when empty or offline, never blocking Home.
5. **Home categories in one row** (requested mid-way): a single horizontally scrolling row instead
   of two rows.

## Approaches considered

- Category ads: app fetches `/firm_ads` and prepends (two requests, the app dedupes, paging breaks
  across pages) vs the server ordering ads first in the same list. Picked the server: one request,
  stable paging.
- Banner destinations: a type select + id in the dashboard vs a validated text field. Picked the
  text field with a format hint: smallest change to an existing form.

## Order

Deploy the backend before releasing the app.
