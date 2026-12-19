# Marketplace API (سوق أجهور)

The contract between the backend and the Android app for the marketplace. Paths are under
`/api/v1`. Every call carries `Authorization: Bearer <token>` (a user's token, or a guest token
from `POST /auth/guest`). **user** below means a signed-in user's token: a guest token gets
`401 unauthorized`.

Real estate (عقارات وأراضي) listings are marketplace listings with a sub-type, a deal and attributes,
plus the `rented` status, wanted requests (طلبات الشراء والإيجار) and saved searches (نبهني): see
`docs/real-estate-api.md`.

Lists answer `{ "data": [...], "meta": { "page", "per_page", "total", "total_pages" } }` and take
`page` and `per_page` (max 100). Errors are always
`{ "error": { "code", "message", "details"? } }`, with `message` in Arabic and ready to show.

Enum values are sent as keys; show the Arabic labels:

| field | values |
|---|---|
| `status` | `pending` قيد المراجعة · `active` نشط · `rejected` مرفوض · `sold` اتباع · `expired` منتهي |
| `price_type` | `fixed` سعر محدد · `negotiable` قابل للتفاوض · `free` ببلاش |
| `condition` | `new` جديد · `like_new` كالجديد · `used` مستعمل |
| report `reason` | `fraud` احتيال · `prohibited` ممنوع بيعه · `wrong_info` معلومات غلط · `duplicate` مكرر · `other` أخرى |

Prices are whole Egyptian pounds (integer). `price` is `null` exactly when `price_type` is `free`.

## Listing lifecycle

```
pending ──approve──▶ active ──sold──▶ sold (final)
   ▲  └──reject──▶ rejected          │
   │                  │ any edit     └─ 30 days ──▶ expired ──renew──▶ active
   └──────────────────┘                                │
   ◀── title / price / new photo edit of active or expired ┘
```

- Every new listing starts `pending` and shows after a reviewer approves it, for 30 days.
- An edit of an `active` or `expired` listing that changes the title, price or price type, or adds a
  photo, sends it back to `pending`. Other edits, and removing or reordering photos, do not.
- Any edit of a `rejected` listing resubmits it (`pending`, `rejection_reason` cleared).
- A `sold` listing cannot be edited.
- Three reports, or a blocked word in the title or description, also send it to `pending`.
- Durations and limits are server configuration; do not hardcode them.

## Photos

`images[]` multipart parts: PNG, JPEG or WebP (checked from the bytes, not the declared type), up to
5 MB each, 1 to 5 per listing, in order; the first is the cover. Location metadata is removed on
upload. Each photo in JSON is:

```json
{ "id": 12, "position": 0, "url": "/rails/active_storage/representations/proxy/…", "thumb_url": "/rails/active_storage/representations/proxy/…" }
```

`url` is up to 1280 px, `thumb_url` up to 400 px, both WebP. They are relative to the API host,
need no token, and never change for a given photo (cache them forever).

## Browse (any token)

### `GET /listing_categories`

```json
{ "data": [ { "id": 1, "name": "موبايلات وأجهزة", "icon": "phones", "position": 1 } ], "meta": { … } }
```

`icon` keys: `phones`, `appliances`, `furniture`, `vehicles`, `livestock`, `agriculture`, `clothes`, `other`.

### `GET /listings`

Query: `category_id`, `q`, `condition`, `price_type`, `min_price`, `max_price`,
`sort` (`newest` default, `price_asc`, `price_desc`), `page`. 20 per page.

- `q` matches every word in the title or description, with Arabic spellings folded
  (أ/إ/آ→ا, ة→ه, ى→ي, diacritics ignored): «تلاجه» finds «تلاجة».
- A free item counts as price 0 in the price filter and sorts.
- An unknown `condition`, `price_type` or `sort`, or a non-numeric price, is `400 bad_request`.

```json
{
  "data": [ {
    "id": 7, "title": "تلاجة توشيبا ١٦ قدم", "price": 4500, "price_type": "negotiable", "condition": "used",
    "cover_thumb_url": "/rails/…", "category": { "id": 2, "name": "أجهزة منزلية", "icon": "appliances" },
    "location_note": "جنب الجامع الكبير", "created_at": "2026-12-03T10:00:00.000+02:00", "is_favorite": false
  } ],
  "meta": { "page": 1, "per_page": 20, "total": 8, "total_pages": 1 }
}
```

The list never contains the seller's phone.

### `GET /listings/:id`

The list fields plus:

```json
{
  "description": "شغالة كويس", "status": "active", "expires_at": "2027-01-02T10:00:00.000+02:00",
  "images": [ { "id": 12, "position": 0, "url": "…", "thumb_url": "…" } ],
  "mine": false,
  "seller": { "id": 3, "first_name": "محمود", "verified": false, "member_since": "2026-01-05", "active_listings_count": 2 },
  "contact": { "phone": "01012345678", "whatsapp_link": "https://wa.me/201012345678" }
}
```

- `contact` is `null` for a guest token: ask the user to sign in before calling.
- Only listings in the market can be opened, except that the owner opens their own in any
  status (`mine: true`). Anything else is `404 not_found`.
- `whatsapp_link` has no message; the app appends `?text=` itself.

## Favorites and reports (user)

| Request | Answer |
|---|---|
| `POST /listings/:id/favorite` | `{ "data": { "listing_id": 7, "is_favorite": true } }`; repeating it is harmless |
| `DELETE /listings/:id/favorite` | `{ "data": { "listing_id": 7, "is_favorite": false } }`; works after the listing left the market |
| `GET /me/favorites` | saved listings still in the market, most recently saved first, list fields |
| `POST /listings/:id/report` `{ reason, note? }` | `201`, no body |

Both are limited to 30 requests a minute per user (`429 rate_limited`). A report of your own
listing is `403 forbidden`; a second report of the same listing is `409 already_reported`.

## My listings (user)

### `POST /listings` (multipart)

Parts: `listing[title]` (3–80), `listing[category_id]`, `listing[condition]`, `listing[price_type]`,
`listing[price]` (omit or empty for `free`), `listing[description]` (≤ 1000, optional),
`listing[location_note]` (≤ 100, optional), `images[]` (1–5 files). Answers `201` with the owner's
view of the listing (below), `status: "pending"`.

### `GET /me/listings?status=`

The user's listings in every status, newest first. `status` takes one value or several
comma-separated (`status=expired,rejected`); an unknown one is `400`. Owner's view of a listing:

```json
{
  "id": 7, "title": "…", "description": "…", "price": 4500, "price_type": "negotiable", "condition": "used",
  "location_note": "…", "status": "active", "rejection_reason": null,
  "category": { "id": 2, "name": "أجهزة منزلية", "icon": "appliances" },
  "cover_thumb_url": "/rails/…", "images": [ … ],
  "approved_at": "…", "expires_at": "…", "days_left": 28, "sold_at": null, "created_at": "…", "updated_at": "…"
}
```

`days_left` is whole days left in the market for an `active` listing, `null` otherwise.

### `PUT /me/listings/:id`

`listing[...]` parts as in create (only the ones that change), and optionally `images[]`: the full
new photo list in order, each part either the id of a photo to keep (a plain value) or a new file.
Photos left out are removed; without `images[]` the photos do not change. Answers with the listing,
whose `status` may now be `pending` (see the lifecycle). Another user's listing is `404`.

### `POST /me/listings/:id/sold`, `POST /me/listings/:id/renew`, `DELETE /me/listings/:id`

`sold` works on an `active` listing, `renew` on an `expired` one (30 more days, no review). Both
answer with the listing. `DELETE` answers `204` and removes the listing and its photos.

## Errors

| HTTP | `code` | `message` |
|---|---|---|
| 422 | `validation_failed` | البيانات المدخلة غير صحيحة. — `details` per field, e.g. `{ "images": ["لازم تضيف صورة واحدة على الأقل"], "title": ["محتوى العنوان أقصر من اللّازم (الحد الأدنى هو 3 حروف)"] }` |
| 422 | `listing_not_active` | الإعلان ده مش نشط |
| 422 | `listing_not_expired` | الإعلان ده مش منتهي، مينفعش يتجدد |
| 422 | `listing_sold` | الإعلان ده اتباع خلاص، مينفعش يتعدّل |
| 403 | `listing_limit_reached` | وصلت للحد الأقصى ٥ إعلانات. بيع أو امسح إعلان الأول. |
| 403 | `listing_daily_limit` | وصلت للحد الأقصى ١٠ إعلانات جديدة في اليوم. جرّب تاني بكرة. |
| 409 | `already_reported` | إنت بلّغت عن الإعلان ده قبل كده، وهنراجعه. |
| 429 | `rate_limited` | طلبات كثيرة، حاول مرة أخرى بعد قليل. |
| 400 | `bad_request` | بيانات ناقصة أو غير صحيحة. — `details.param` names the bad parameter |
| 401 | `unauthorized` | يجب تسجيل الدخول أولاً. |
| 403 | `forbidden` | غير مسموح لك بتنفيذ هذا الإجراء. |
| 404 | `not_found` | العنصر غير موجود. |

Show `listing_limit_reached` and `listing_daily_limit` as a dialog; show `validation_failed`
details under their fields. The limit counts in the messages follow the server configuration.

`listing_limit_reached` applies when a listing would become pending or active: create, renew, and
an edit that resubmits a rejected or expired listing.

## Notifications

Pushes to the listing's owner carry `screen: "my_listing"`, `id` and `listing_id` (the listing id)
and `type: "listing_status"`; open the listing in "إعلاناتي". See `docs/push-notifications.md`.

| `kind` | when | body |
|---|---|---|
| `listing_approved` | a reviewer approves | إعلانك «…» اتنشر في سوق أجهور ✅ |
| `listing_rejected` | a reviewer rejects | إعلانك «…» محتاج تعديل: {السبب} |
| `listing_expiring` | 3 days before `expires_at`, once | إعلانك «…» هيخلص بعد ٣ أيام. لو لسه عايز تبيع، جدّده من إعلاناتي. |
| `listing_expired` | the daily job closes it | إعلانك «…» خلص. جدّده لو لسه عايز تبيع. |

## Reviewers (admin, super_admin)

| Request | Answer |
|---|---|
| `GET /admin/listings?status=pending` | oldest first; listing JSON plus `owner { id, name, phone }`, `flagged_at`, `flag_reason`, `reviewed_at`, `reports_count`, `reports [{ reason, label, note, created_at }]`; `meta.rejection_reasons` holds the preset reasons |
| `GET /admin/listings/:id` | one listing, same shape |
| `PATCH /admin/listings/:id/approve` | pending or rejected → active for 30 days; `422 already_reviewed` otherwise |
| `PATCH /admin/listings/:id/reject` `{ reason }` | pending, or active to take it down → rejected; `400` without a reason |
| `DELETE /admin/listings/:id` | `204`; removed for good |
