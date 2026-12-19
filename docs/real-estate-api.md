# Real estate API (عقارات وأراضي)

The real estate section of the market, for the Android app. Real estate listings **are** marketplace
listings (`docs/marketplace-api.md`): same endpoints, statuses, photos, favorites, reports, review,
expiry and notifications. They add a sub-type, a deal, structured attributes, and the "مطلوب" and
"نبهني" features.

Paths are under `/api/v1`. Every call carries `Authorization: Bearer <token>`; **user** means a
signed-in user's token (a guest token gets `401`). Errors are always
`{ "error": { "code", "message", "details"? } }` with Arabic messages ready to show.

Nothing existing is renamed or removed. Old Android versions never see real estate: their `price` is
the price per unit here (m², قيراط, month), which they would show as the whole price. The market
(`GET /listings`), `GET /listing_categories` and the home feed leave it out unless the client is the
PWA (`X-Platform: web` or `ios`) or the Android app from `real_estate_min_app_version`
(`config/marketplace.yml`, `10.1.0`; empty in development, test and staging) on, by `X-Platform` /
`X-App-Version` (or the device's registration).
Posting straight into the section answers `422` with "اختار نوع العقار (شقة، بيت، أرض…)" on `category`.

| Endpoint | Change |
|---|---|
| `GET /listing_categories` | each category gains `key`, `parent_id`, `max_images`, `sub_types` |
| `GET /listing_categories/:id/attributes` | **new**: the listing form of a category |
| `POST /listings`, `PUT /me/listings/:id` | accept the real estate fields and `listing[attributes][…]`; up to 10 photos for real estate |
| `GET /listings` | new filters; price filters and sorting use the whole price |
| listing JSON (all listing endpoints) | new fields (below); `condition` is `null` for real estate |
| `POST /me/listings/:id/rented`, `POST /me/listings/:id/available` | **new** |
| `POST /listings/:id/report` | new reasons `already_closed`, `fake` |
| `GET/POST /wanted_requests`, `GET /wanted_requests/:id`, `GET /wanted_requests/:id/contact` | **new** (مطلوب) |
| `GET /me/wanted_requests`, `POST /me/wanted_requests/:id/close` | **new** |
| `GET/POST /me/saved_searches`, `PATCH/DELETE /me/saved_searches/:id`, `POST /me/saved_searches/:id/open` | **new** (نبهني) |
| `PATCH /admin/listings/:id/inspection` | **new**, reviewers |
| `GET /admin/wanted_requests`, `GET /admin/wanted_requests/:id`, `PATCH …/approve`, `PATCH …/reject` | **new**, reviewers |
| `GET /me/summary` | `listings` gains a `rented` count |

## Sub-types and attributes

عقارات وأراضي (`key: real_estate`) has five sub-types; a listing always sits in one of them:

| key | name | fields (* required) |
|---|---|---|
| `flat` | شقة | area_m2*, floor, rooms*, bathrooms, furnishing*, meters, deposit (rent only), available_from |
| `house` | بيت | area_m2*, floors_count, rooms, furnishing, meters |
| `farm_land` | أرض زراعية | area_sahm*, irrigation*, access, current_crop, soil, available_from |
| `building_plot` | أرض مباني | area_m2*, inside_kordon*, street_width_m, utilities |
| `shop` | محل / مخزن | area_m2*, street_width_m, on_main_street, suitable_for |
| all of them | | papers_status* (مسجل / عقد ابتدائي / حيازة / توكيل) |

The definitions live in the database (`listing_attribute_definitions`), so a new section or field is
data, not an app release: build the form from the endpoint below rather than from this table.
Values are sent and stored as the option `value` (English keys); show the `label`.

**Land units.** Farm land is stored as a whole number of **سهم**: 1 فدان = 24 قيراط, 1 قيراط = 24 سهم,
and 1 قيراط ≈ 175.03 m². The form can take فدان / قيراط / سهم and send the total in سهم
(1 فدان 3 قيراط = 27 قيراط = 648 سهم).

### `GET /listing_categories`

Top-level categories only; one with sub-types lists them:

```json
{
  "id": 9, "name": "عقارات وأراضي", "icon": "real_estate", "position": 9,
  "key": "real_estate", "parent_id": null, "max_images": 10,
  "sub_types": [
    { "id": 10, "name": "شقة", "icon": "flat", "position": 0, "key": "flat", "parent_id": 9, "max_images": 10, "sub_types": [] },
    { "id": 11, "name": "بيت", "icon": "house", "position": 1, "key": "house", "parent_id": 9, "max_images": 10, "sub_types": [] }
  ]
}
```

### `GET /listing_categories/:id/attributes`

Public. Everything the listing form of a category needs, with Arabic labels. For a category
outside real estate, `attributes`, the deal lists and `price_units` are empty.

```json
{
  "data": {
    "category": { "id": 10, "name": "شقة", "key": "flat", "parent_id": 9, "max_images": 10, "…": "…" },
    "attributes": [
      { "key": "papers_status", "type": "enum", "label": "الورق", "unit": null, "required": true, "sort_order": 0,
        "options": [ { "value": "registered", "label": "مسجل" }, { "value": "preliminary_contract", "label": "عقد ابتدائي" },
                     { "value": "possession", "label": "حيازة" }, { "value": "power_of_attorney", "label": "توكيل" } ],
        "min": null, "max": null, "integer": null, "deal_type": null },
      { "key": "area_m2", "type": "number", "label": "المساحة", "unit": "م²", "required": true, "sort_order": 0,
        "options": null, "min": 5.0, "max": 100000.0, "integer": true, "deal_type": null },
      { "key": "meters", "type": "multi_enum", "label": "العدادات", "required": false,
        "options": [ { "value": "electricity", "label": "كهرباء" }, { "value": "water", "label": "مياه" }, { "value": "gas", "label": "غاز" } ] },
      { "key": "deposit", "type": "number", "label": "التأمين", "unit": "ج", "required": false,
        "min": 0.0, "max": 10000000.0, "integer": true, "deal_type": "rent" },
      { "key": "available_from", "type": "text", "label": "متاحة من", "required": false, "max": 40.0 }
    ],
    "real_estate": true,
    "deal_types": [ { "value": "sale", "label": "البيع" }, { "value": "rent", "label": "الإيجار" } ],
    "rent_periods": [ { "value": "monthly", "label": "شهري" }, { "value": "yearly", "label": "سنوي" }, { "value": "season", "label": "موسم" } ],
    "advertiser_types": [ { "value": "owner", "label": "المالك" }, { "value": "broker", "label": "سمسار" } ],
    "price_units": {
      "sale": [ { "value": "total", "label": "إجمالي" }, { "value": "per_m2", "label": "المتر" } ],
      "rent": [ { "value": "per_month", "label": "الشهر" }, { "value": "total", "label": "إجمالي" } ]
    },
    "listing_days": 60
  }
}
```

- `type`: `number` (between `min` and `max`; whole numbers when `integer`), `enum` (one option),
  `multi_enum` (several), `text` (up to `max` characters), `bool`.
- `deal_type`: the field applies only to that deal (`deposit` is rent only). Hide it otherwise.
- `price_units` by deal: which units the sub-type takes (farm land: `per_qirat` for sale,
  `per_feddan_year` for rent; plots also `per_qirat`).

## Creating and editing a listing

`POST /listings` (multipart, as today) and `PUT /me/listings/:id` take, besides the usual fields:

| field | values | |
|---|---|---|
| `listing[deal_type]` | `sale` \| `rent` | required for real estate |
| `listing[rent_period]` | `monthly` \| `yearly` \| `season` | required for rent priced `total`; set automatically for `per_month` (monthly) and `per_feddan_year` (yearly) |
| `listing[advertiser_type]` | `owner` \| `broker` | required for real estate |
| `listing[price_unit]` | `total` \| `per_m2` \| `per_qirat` \| `per_feddan_year` \| `per_month` | required; must be one the sub-type takes for the deal |
| `listing[location_area]` | text, up to 60 | the area or حوض name, **never a full address** |
| `listing[attributes][<key>]` | see the form | a list for `multi_enum`: `listing[attributes][meters][]=water` |
| `images[]` | up to **10** for real estate (5 elsewhere) | |

- `price` is the price **per unit** (per قيراط, per m², a month's rent…); `total_price` is worked out.
  Real estate cannot be free. `condition` is not used (send nothing; it comes back `null`).
- On edit, `attributes` are **merged** over the stored ones: send only what changed; an empty value
  removes one.
- These fields are refused outside real estate ("مش متاح في القسم ده"), and so is any attribute.
- `is_inspected` is set by reviewers only; an owner's value is ignored.

Example request (farm land for sale, priced per قيراط):

```
POST /api/v1/listings   (multipart)
listing[category_id]=12  listing[title]=أرض زراعية على الطريق  listing[price]=300000  listing[price_type]=fixed
listing[deal_type]=sale  listing[advertiser_type]=owner  listing[price_unit]=per_qirat  listing[location_area]=حوض الشيخ
listing[attributes][area_sahm]=288  listing[attributes][irrigation]=canal  listing[attributes][access]=road
listing[attributes][current_crop]=قمح  listing[attributes][papers_status]=registered
images[]=<file>
```

`201`, pending review:

```json
{
  "data": {
    "id": 1160, "title": "أرض زراعية على الطريق", "price": 300000, "price_type": "fixed", "condition": null,
    "status": "pending",
    "category": { "id": 12, "name": "أرض زراعية", "icon": "farm_land", "key": "farm_land", "parent_id": 9 },
    "sub_type": "farm_land", "deal_type": "sale", "rent_period": null, "advertiser_type": "owner",
    "price_unit": "per_qirat", "location_area": "حوض الشيخ", "is_inspected": false,
    "total_price": 3600000,
    "price_text": "٣٠٠٬٠٠٠ ج للقيراط · إجمالي ٣٫٦ مليون",
    "area_display": [ "١٢ قيراط", "٠٫٥ فدان", "٢٨٨ سهم", "≈ ٢٬١٠٠ م²" ],
    "facts": [ "١٢ قيراط", "ري ترعة", "على طريق", "مزروعة قمح", "ورق مسجل" ],
    "attributes": { "papers_status": "registered", "area_sahm": 288, "irrigation": "canal", "access": "road", "current_crop": "قمح" },
    "rented_at": null,
    "…": "the usual listing fields (images, expires_at, can, …)"
  }
}
```

Bad input answers `422 validation_failed` with one Arabic message per field. Attribute errors are
under `attributes.<key>`:

```json
{
  "error": {
    "code": "validation_failed",
    "message": "البيانات المدخلة غير صحيحة.",
    "details": {
      "advertiser_type": [ "لازم تحدد المعلن" ],
      "price_unit": [ "اختار السعر بـ: إجمالي، المتر" ],
      "attributes.papers_status": [ "لازم تحدد الورق" ],
      "attributes.area_m2": [ "لازم تحدد المساحة" ],
      "attributes.rooms": [ "عدد الأوض لازم يكون رقم صحيح من ١ لـ ٢٠" ],
      "attributes.furnishing": [ "التشطيب: اختار من الاختيارات المتاحة" ],
      "attributes.deposit": [ "التأمين للإيجار بس" ],
      "attributes.garden": [ "الحقل ده مش موجود في القسم ده" ]
    }
  }
}
```

**Review after an edit.** As for every listing, an edit of a live (active, expired or rented)
listing goes back to review when its title, price or price type changes, or a photo is added. For
real estate also its deal, rent period, price unit or any attribute. The area name
(`location_area`) and the description do not.

## What the listing JSON adds

On every listing endpoint (list, details, my listings, favorites, admin). Outside real estate these
are `null` or empty, `total_price` is the price and `price_text` the usual one ("٤٬٥٠٠ ج").

| field | |
|---|---|
| `sub_type` | `flat` … or null |
| `deal_type`, `rent_period`, `advertiser_type`, `price_unit`, `location_area` | as sent |
| `is_inspected` | an admin saw the property (تمت المعاينة): show a badge |
| `total_price` | the whole price in pounds: per_m2 × m², per_qirat × قيراط, per_feddan_year × فدان (a year's rent); otherwise the price |
| `price_text` | ready to show: "٣٠٠٬٠٠٠ ج للقيراط · إجمالي ٣٫٦ مليون", "٢٬٥٠٠ ج شهرياً", "٣٠٬٠٠٠ ج سنوياً · قابل للتفاوض", "١٫٢٥ مليون ج", "٢٠٬٠٠٠ ج للفدان في السنة · إجمالي ١٠٬٠٠٠ ج في السنة" |
| `area_display` | land in every unit (farm land: "١٢ قيراط", "٠٫٥ فدان", "٢٨٨ سهم", "≈ ٢٬١٠٠ م²"; a plot: "١٥٠ م²", "≈ ٠٫٨٦ قيراط", "≈ ٢١ سهم"); one entry for the others ("١٢٠ م²") |
| `facts` | 3 to 5 chips for the card: "٣ أوض", "١٢٠ م²", "الدور التاني", "مفروشة", "ورق مسجل" |
| `attributes` | the raw values (not in the list endpoint) |
| `attribute_rows` | details and admin only: `[{ key, label, value, text }]` in the form's order |
| `rented_at` | when it was closed as rented |

Rounding: a converted m² figure is rounded to the nearest 10 from 1,000 m² up (to the metre below),
فدان and قيراط to two decimals, سهم to a whole; `total_price` to the pound. A فدان figure under 0.1
is left out.

Details (`GET /listings/:id`) add the rows:

```json
"attribute_rows": [
  { "key": "papers_status", "label": "الورق", "value": "registered", "text": "مسجل" },
  { "key": "area_sahm", "label": "المساحة", "value": 288, "text": "١٢ قيراط · ٠٫٥ فدان · ٢٨٨ سهم · ≈ ٢٬١٠٠ م²" },
  { "key": "irrigation", "label": "الري", "value": "canal", "text": "ترعة" },
  { "key": "access", "label": "الوصول", "value": "road", "text": "على طريق" },
  { "key": "current_crop", "label": "الزرعة الحالية", "value": "قمح", "text": "قمح" }
]
```

## Browsing: `GET /listings`

New filters, combinable with the existing ones (`category_id`, `q`, `condition`, `price_type`,
`min_price`, `max_price`, `sort`, `page`). An unknown value answers `400 bad_request`.

| param | |
|---|---|
| `category_id` | a sub-type, or عقارات وأراضي for all of them |
| `sub_type` | `flat,house` (comma-separated) |
| `deal_type` | `sale` \| `rent` |
| `min_price`, `max_price` | on the **whole** price (`total_price`), for every category |
| `min_area`, `max_area`, `area_unit` | `area_unit` = `m2` (default) or `qirat` |
| `rooms` | exact counts, `2,3` |
| `furnishing` | `empty,furnished,super_lux,semi_finished` |
| `inside_kordon` | `yes,no,unsure` |
| `irrigation` | `canal,pump,artesian` |
| `advertiser_type` | `owner` \| `broker` |
| `is_inspected` | `true` |
| `sort` | `newest` (default), `price_asc`, `price_desc` (by the whole price) |

```
GET /api/v1/listings?category_id=9&irrigation=canal&area_unit=qirat&min_area=10&sort=price_asc
```

```json
{
  "data": [
    {
      "id": 1162, "title": "أرض زراعية على الطريق", "price": 300000, "price_type": "fixed", "condition": null,
      "cover_thumb_url": "/rails/active_storage/representations/proxy/…",
      "category": { "id": 12, "name": "أرض زراعية", "icon": "farm_land", "key": "farm_land", "parent_id": 9 },
      "location_note": null, "created_at": "2026-12-18T10:31:49.505+02:00", "is_favorite": false,
      "sub_type": "farm_land", "deal_type": "sale", "rent_period": null, "advertiser_type": "owner",
      "price_unit": "per_qirat", "location_area": "حوض الشيخ", "is_inspected": false,
      "total_price": 3600000, "price_text": "٣٠٠٬٠٠٠ ج للقيراط · إجمالي ٣٫٦ مليون",
      "area_display": [ "١٢ قيراط", "٠٫٥ فدان", "٢٨٨ سهم", "≈ ٢٬١٠٠ م²" ],
      "facts": [ "١٢ قيراط", "ري ترعة", "على طريق", "مزروعة قمح", "ورق مسجل" ]
    }
  ],
  "meta": { "page": 1, "per_page": 20, "total": 1, "total_pages": 1 }
}
```

## Rented (اتأجر)

A new status, `rented`, beside `sold`, for **rent** listings:

| endpoint | from → to | errors |
|---|---|---|
| `POST /me/listings/:id/rented` | `active` → `rented` | `listing_not_active`, `listing_not_for_rent` ("الإعلان ده للبيع مش للإيجار") |
| `POST /me/listings/:id/available` (متاحة تاني) | `rented` → `active` for another 60 days, **without review** | `listing_not_rented`, `listing_limit_reached` |
| `POST /me/listings/:id/sold` | refused for a rent listing | `listing_for_rent` |

```json
{ "data": { "id": 1163, "status": "rented", "rented_at": "2026-12-18T10:31:49.625+02:00", "deal_type": "rent", "price_text": "٢٬٥٠٠ ج شهرياً", "…": "…" } }
```

A rented listing is out of the market. Editing it without a reviewed change (above) keeps it rented;
a reviewed change sends it to `pending`. `GET /me/listings?status=rented` lists them.

## 60 days

Real estate listings stay in the market **60 days** after approval, renewal or "متاحة تاني" (30 for the
rest of the market; `MARKETPLACE_REAL_ESTATE_LISTING_DAYS`). The expiry reminders and the daily
expiry work as for any listing.

## Reports and review

- New report reasons: `already_closed` (اتأجر/اتباع خلاص) and `fake` (إعلان وهمي).
- The reviewers' preset reject reasons add "معلومات المساحة أو السعر غير منطقية" and "إعلان وهمي"
  (`meta.rejection_reasons` of `GET /admin/listings`).
- `PATCH /admin/listings/:id/inspection` `{ "is_inspected": true }` (reviewers) marks تمت المعاينة;
  `false` takes it off. Answers the admin listing JSON, which shows the attributes (`attribute_rows`).

## مطلوب (wanted requests)

What residents are looking for. Reviewed like listings, shown **30 days** after approval
(`MARKETPLACE_WANTED_REQUEST_DAYS`), at most **3** open (pending or active) per user
(`403 wanted_limit_reached`).

Statuses: `pending`, `active`, `rejected` (with `rejection_reason`), `closed`, `expired`.

### `POST /wanted_requests` (user)

```json
{
  "wanted_request": {
    "category_id": 10, "deal_type": "rent", "title": "مطلوب شقة إيجار لعريس",
    "details": "أوضتين أو ٣، دور أول أو تاني", "budget_max": 2000,
    "area_min": 90, "area_max": 140, "area_unit": "m2",
    "attributes": { "rooms": "2", "furnishing": "empty" }
  }
}
```

- `category_id`: a real estate sub-type. `deal_type`: `buy` | `rent`. `title`: 5 to 80 characters.
- `area_min` / `area_max` in `area_unit` (`m2` default, or `qirat`); stored in m².
- `attributes`: the sub-type's fields, checked like a listing's, none required.
- `budget_max`: in pounds (a month's rent for `rent`).

`201`:

```json
{
  "data": {
    "id": 198, "title": "مطلوب شقة إيجار لعريس", "details": "أوضتين أو ٣، دور أول أو تاني",
    "deal_type": "rent",
    "category": { "id": 10, "name": "شقة", "icon": "flat", "key": "flat", "parent_id": 9 }, "sub_type": "flat",
    "budget_max": 2000, "area_min_m2": 90.0, "area_max_m2": 140.0,
    "attributes": { "rooms": 2, "furnishing": "empty" },
    "facts": [ "من ٩٠ لـ ١٤٠ م²", "أوضتين", "فاضية", "لحد ٢٬٠٠٠ ج في الشهر" ],
    "status": "pending", "rejection_reason": null,
    "created_at": "2026-12-18T10:31:49.649+02:00", "approved_at": null, "expires_at": null, "closed_at": null,
    "mine": true, "can": { "close": true, "contact": false, "review": false }
  }
}
```

### `GET /wanted_requests`

Public. Active, unexpired requests, newest first, paginated. Filters: `category_id` (a sub-type or
the whole section), `sub_type` (`flat,house`), `deal_type` (`buy` | `rent`). Never carries a phone.
`GET /wanted_requests/:id` returns one (the requester also sees their own in any status).

### `GET /wanted_requests/:id/contact` (user) — عندي اللي بيدوّر عليه

For a signed-in user other than the requester (`403` for the requester), on an active request
(`404` otherwise):

```json
{
  "data": {
    "phone": "01012345678",
    "whatsapp_link": "https://wa.me/201012345678?text=%D8%A7%D9%84%D8%B3%D9%84%D8%A7%D9%85…",
    "message": "السلام عليكم، بخصوص طلبك «مطلوب شقة إيجار لعريس» على تطبيق أجهور الكبرى: عندي اللي بتدوّر عليه.",
    "first_name": "أبو علي"
  }
}
```

Call `phone`, or open `whatsapp_link` (the message is already in it).

### `GET /me/wanted_requests` and `POST /me/wanted_requests/:id/close` (user)

All of the user's requests, newest first (`?status=pending,active` to filter). Close marks one
`closed` (final); `422 wanted_request_not_open` if it is not pending or active.

### Review (reviewers)

`GET /admin/wanted_requests?status=pending` (with `meta.rejection_reasons` and the requester's
phone), `GET /admin/wanted_requests/:id`, `PATCH /admin/wanted_requests/:id/approve`,
`PATCH /admin/wanted_requests/:id/reject` `{ "reason": "…" }`. The requester gets a
`wanted_request_approved` / `wanted_request_rejected` notification (screen `my_wanted_request`).
On the dashboard: `/admin/wanted_requests` and the review queue.

## نبهني (saved searches)

A user's alerts on the real estate market: the `GET /listings` filters saved under a label. At most
**10** per user (`403 saved_search_limit`).

### `POST /me/saved_searches` (user)

```json
{ "saved_search": { "category_id": 10, "label": "شقة للإيجار", "filters": { "deal_type": "rent", "rooms": "2,3", "max_price": 2500 } } }
```

- `category_id`: عقارات وأراضي or a sub-type ("التنبيهات متاحة لقسم العقارات بس" otherwise).
- `filters`: any of the `GET /listings` filters above (an unknown value is `400`).
- `label` is optional: by default the sub-type and the deal ("أرض زراعية للبيع").

`201`:

```json
{
  "data": {
    "id": 90, "label": "شقة للإيجار", "summary": "٢–٣ أوض · لحد ٢٬٥٠٠ ج",
    "category": { "id": 10, "name": "شقة", "icon": "flat", "key": "flat", "parent_id": 9 },
    "filters": { "deal_type": "rent", "max_price": "2500", "rooms": "2,3" },
    "is_enabled": true, "new_matches_count": 0,
    "last_opened_at": null, "last_notified_at": null, "created_at": "2026-12-18T10:31:49.671+02:00"
  }
}
```

- `GET /me/saved_searches`: the user's alerts, newest first, each with `new_matches_count` (matching
  listings approved since it was last opened, for "إعلانين جداد يناسبوك ←").
- `PATCH /me/saved_searches/:id` `{ "saved_search": { "is_enabled": false } }`: switch off or on;
  `label` and `filters` can change too.
- `DELETE /me/saved_searches/:id`: `204`.
- `POST /me/saved_searches/:id/open`: call it when showing its results (`GET /listings` with
  `category_id` and `filters`); `new_matches_count` starts again from 0.

### The push

When a reviewer approves a real estate listing for the first time (approving an edited one again
sends nothing), every enabled saved search it matches (in its sub-type or the whole section) gets a
push, except the listing owner's own:

- "إعلان جديد يناسبك" / "إعلان جديد يناسب تنبيه «شقة للإيجار»: شقة أوضتين للإيجار" (kind
  `saved_search_match`);
- at most **one push per saved search per hour** (`MARKETPLACE_SAVED_SEARCH_PUSH_GAP_MINUTES`).
  Matches inside the hour are sent together when it ends: "إعلانين جداد تناسب تنبيه «شقة للإيجار»"
  (kind `saved_search_matches`), or the single listing if only one is left in the market.

Both open screen `saved_search` with the search's id: show its results and call `open`.

## Notifications

New kinds (`docs/push-notifications.md`): `wanted_request_approved`, `wanted_request_rejected`
(screen `my_wanted_request`), `saved_search_match`, `saved_search_matches` (screen `saved_search`).
Older apps open the inbox for screens they do not know.
