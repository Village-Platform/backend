# Home and Discover API

What the backend gives the new Home and Discover screens. Paths are under `/api/v1`, and every
call carries `Authorization: Bearer <token>` (a user's token or a guest token). **user** below
means a signed-in user's token; a guest token gets `401 unauthorized`.

Nothing here renames or removes a field. Old app versions keep reading `working_hours` (free text)
and everything else they read today. The new fields are additions.

| Endpoint | Change |
|---|---|
| `GET /home` | new |
| `GET /me/summary` | new |
| `GET /firms`, `GET /categories/:id/firms` | new filters `open_now`, `featured`, `min_lat`/`max_lat`/`min_lng`/`max_lng`; `q` now ignores Arabic spelling differences |
| firm JSON (every firm endpoint) | new fields `is_open_now`, `status_text`, `is_24h`, `hours_note`, `hours`, `is_featured` |
| `POST /firms`, `PATCH /firms/:id` | accept `hours`, `same_hours`, `is_24h`, `hours_note` (and `is_featured` for moderators) |

## Opening hours

### Days and times

- Days run **Saturday first**: `0` السبت, `1` الأحد, `2` الاثنين, `3` الثلاثاء, `4` الأربعاء, `5` الخميس, `6` الجمعة.
- Times are `"HH:MM"` on a 24-hour clock, in Cairo time. When the server reads them it also accepts
  Arabic digits (`"٠٩:٣٠"`), and `"24:00"` means midnight.
- **A closing time not after the opening time runs past midnight** into the next day:
  `15:00 → 00:00` closes at midnight, and `18:00 → 02:00` is still open at 01:30 the next morning.
  Equal times (`00:00 → 00:00`) mean open all day.
- A day can have several ranges (a clinic open `09:00–13:00` and `17:00–22:00`).
- A day with no row is unknown. A day with `is_closed: true` is a day off.

### Firm JSON

The new fields sit next to the existing ones:

```jsonc
{
  "id": 12,
  "name": "صيدلية النور",
  "latitude": 30.298964,           // the map location; null when there is none
  "longitude": 31.143155,
  "working_hours": "من ١٠ إلى ١٠",   // old free text, unchanged, for old app versions
  "is_open_now": true,              // null when the hours are unknown
  "status_text": "مفتوح · يقفل ١٠ بالليل",
  "is_24h": false,
  "hours_note": null,               // e.g. "بالحجز المسبق"
  "hours": [
    { "day_of_week": 0, "is_closed": false, "opens_at": "10:00", "closes_at": "22:00" },
    { "day_of_week": 6, "is_closed": true,  "opens_at": null,    "closes_at": null }
  ],
  "is_featured": false,
  "status": "active",
  // … category, attachments, can, etc. as before
}
```

`hours` is sorted by day and then by opening time.

### `is_open_now` and `status_text`

The server works these out at request time, in Africa/Cairo, wherever the phone is. They are in
Egyptian Arabic with Arabic digits, ready to show:

| Situation | `is_open_now` | `status_text` |
|---|---|---|
| open, closes later | `true` | `مفتوح · يقفل ١٢ بالليل` |
| open, the range covers the whole day | `true` | `مفتوح` |
| closed, opens later today | `false` | `مقفول · يفتح ١٠ الصبح` |
| closed, opens tomorrow | `false` | `مقفول · يفتح بكرة ٥ العصر` |
| closed, opens later in the week | `false` | `مقفول · يفتح الاتنين ٩ الصبح` |
| closed, no opening in the coming week | `false` | `مقفول` |
| `is_24h` | `true` | `مفتوح ٢٤ ساعة` |
| hours unknown (no rows, not 24h) | `null` | `null` (show nothing, or the old `working_hours`) |
| a `hours_note` is set | as above (or `null`) | the note, e.g. `بالحجز المسبق` |

The time of day reads الصبح (5–11), الضهر (12–2), العصر (3–5), or بالليل (6 pm–4 am), with
minutes when they are not zero (`٩:٣٠ الصبح`). The status can be up to a minute old on `/home`
(see caching), and is current everywhere else.

### Sending hours (create and edit)

`POST /firms` and `PATCH /firms/:id` take either shape inside `firm`:

```jsonc
// Per day. Several ranges for one day are fine.
"hours": [
  { "day_of_week": 0, "opens_at": "09:00", "closes_at": "13:00" },
  { "day_of_week": 0, "opens_at": "17:00", "closes_at": "22:00" },
  { "day_of_week": 6, "is_closed": true }
]

// Shortcut: the same hours every day, except closed_days.
"same_hours": { "opens_at": "15:00", "closes_at": "00:00", "closed_days": [6] }
```

and, with either, or alone:

```jsonc
"is_24h": true,
"hours_note": "بالحجز المسبق"     // max 100 characters; "" clears it
```

- Sending `hours` or `same_hours` **replaces all** of the firm's rows. `"hours": []` clears them
  (hours unknown). Leave both out to keep the rows as they are.
- `same_hours` wins if both are sent.
- An invalid day or time gives `422 validation_failed`, with the message under
  `details.hours`, and saves nothing:

```json
{ "error": { "code": "validation_failed", "message": "البيانات المدخلة غير صحيحة.",
  "details": { "hours": ["مواعيد العمل لازم تكون بالشكل ده: 10:00 أو 23:30، واليوم من 0 (السبت) لـ 6 (الجمعة)."] } } }
```

- A change to the hours counts as an edit for review, the same as any other field. If the editor
  cannot publish directly, an approved firm goes back to `pending`.
- `is_featured` (boolean) is accepted only from moderators (super admins); others' values are
  ignored. Admins can also set it, the hours, 24h and the note from `/admin/firms/:id/edit`.

## `GET /firms`: Discover filters

New query parameters, which combine with each other and with the existing ones (`category_id`,
`q`, `mine`, `review`, `page`, `per_page`):

| Param | Meaning |
|---|---|
| `open_now=true` | only firms open right now in Cairo, including ranges past midnight and 24h firms. Firms with unknown hours are left out. |
| `category_id=3` | as before |
| `q=صيدليه الامل` | name search, now Arabic-normalized on both sides: أ/إ/آ → ا, ة → ه, ى → ي, diacritics and tatweel ignored |
| `featured=true` | only featured firms |
| `min_lat`, `max_lat`, `min_lng`, `max_lng` | only firms whose location is inside the box. Send all four or none: a partial or non-numeric box is `400 bad_request`. Firms without a location are left out. |

```
GET /api/v1/firms?open_now=true&category_id=3&q=صيدليه
GET /api/v1/firms?min_lat=30.28&max_lat=30.32&min_lng=31.12&max_lng=31.17&per_page=50
```

The response is the usual list: `{ "data": [firm, …], "meta": { "page", "per_page", "total", "total_pages" } }`.
The public list is still in random order (as today), so sort on the device if you need distance order.

## `GET /home`

One call for the whole home screen. Public: a guest token gets `user: null`.

```json
{
  "data": {
    "user": {
      "id": 7,
      "first_name": "خالد",
      "avatar_initial": "خ",
      "avatar_url": null,
      "unread_notifications_count": 3
    },
    "categories": [
      { "id": 1, "name": "صيدليات", "description": null, "icon": "pharmacy",
        "icon_url": "/api/v1/categories/1/icon?v=9f2c…", "position": 1, "active": true }
    ],
    "latest_news": {
      "featured": {
        "id": 41, "title": "افتتاح الوحدة الصحية الجديدة", "body": "النص كامل …", "kind": "news",
        "type_label": "خبر", "published_at": "2026-12-05T10:00:00.000+02:00",
        "review_status": "approved", "rejection_reason": null,
        "author": { "id": 1, "name": "إدارة التطبيق" },
        "attachments": [ { "id": 5, "url": "/rails/active_storage/blobs/proxy/…/cover.jpg", "content_type": "image/jpeg" } ],
        "can": { "update": false, "destroy": false, "review": false }
      },
      "items": [
        { "id": 40, "title": "انقطاع المياه يوم الخميس", "kind": "announcement", "type_label": "إعلان",
          "excerpt": "تنقطع المياه من الساعة ٩ الصبح …", "cover_url": null,
          "published_at": "2026-12-04T18:30:00.000+02:00" },
        { "id": 39, "title": "وفاة الحاج محمود", "kind": "deaths", "type_label": "وفاة",
          "excerpt": "…", "cover_url": null, "published_at": "2026-12-04T09:00:00.000+02:00" }
      ]
    },
    "new_in_market": [
      { "id": 88, "title": "عجلة أطفال", "cover_thumb_url": "/rails/active_storage/representations/proxy/…",
        "price": 4500, "price_type": "negotiable", "price_text": "٤٬٥٠٠ ج · قابل للتفاوض",
        "created_at": "2026-12-05T11:20:00.000+02:00" },
      { "id": 87, "title": "كنبة", "cover_thumb_url": "/rails/active_storage/representations/proxy/…",
        "price": null, "price_type": "free", "price_text": "ببلاش", "created_at": "2026-12-05T09:02:00.000+02:00" }
    ],
    "featured_businesses": [
      { "id": 12, "name": "صيدلية النور", "is_open_now": true, "status_text": "مفتوح · يقفل ١٢ بالليل",
        "latitude": 30.298964, "longitude": 31.143155, "is_featured": true, "…": "the full firm JSON above" }
    ],
    "emergency_numbers": [
      { "id": 1, "name": "الإسعاف", "number": "123", "icon": "ambulance", "home_label": "الإسعاف" },
      { "id": 2, "name": "شرطة النجدة", "number": "122", "icon": "police", "home_label": "النجدة" },
      { "id": 3, "name": "المطافئ والحماية المدنية", "number": "180", "icon": "fire", "home_label": "المطافئ" }
    ]
  }
}
```

| Section | What is in it |
|---|---|
| `user` | `null` for a guest. `first_name` is the first word of the name; `avatar_initial` its first letter, for the letter avatar when `avatar_url` is null. `unread_notifications_count` is the same count as `meta.unread_count` on `/notifications`. |
| `categories` | the active categories in their dashboard order, same JSON as `/categories` (`icon` key + `icon_url`, Arabic `name`) |
| `latest_news` | `featured`: the newest published article in full (the `/articles/:id` JSON plus `type_label`); `items`: the next 2, short. `type_label` is خبر / إعلان / مقال / وفاة. `featured` is `null` and `items` empty when nothing is published. |
| `new_in_market` | the 6 newest active listings. `price_text` is ready to show: `٤٬٥٠٠ ج`, `٤٬٥٠٠ ج · قابل للتفاوض`, or `ببلاش`. `deal_type` (`sale` / `rent`) is set only on real estate, whose `price` is per unit (m², قيراط, month): show its `price_text`. Apps before real estate never get one (`docs/real-estate-api.md`). |
| `featured_businesses` | up to 5 active firms with `is_featured: true`, picked at random, in the full firm JSON with `is_open_now` / `status_text` |
| `emergency_numbers` | the Home shortcuts: numbers marked "show on Home" at `/admin/emergency_numbers`, in display order. `id`, `name`, `number` as before; `icon` and `home_label` (the short label, or the name) are additive. The whole directory is `GET /emergency_numbers` below. |

**Caching:** every section except `user` is the same for everyone and is cached on the server for
60 seconds. So a new article, listing or number can take up to a minute to appear, the random pick
of featured firms changes at most once a minute, and their `is_open_now` can be a minute old.
The `can` objects inside are the guest view: open the item itself for the current user's
permissions. `user` is never cached.

**Cost:** a fixed number of queries whatever the data size (a spec checks this). Uncached, it took
a median of 47 ms (max 64 ms) locally, with 79 firms (10 featured, with hours), 41 articles and
84 listings. The body was about 14 KB.

## `GET /emergency_numbers`

The emergency directory in one answer, for the app's emergency screen and its Home shortcuts.
Admins manage it at `/admin/emergency_numbers`. Needs a guest or user token, like the rest of the API.

```json
{
  "data": {
    "categories": [
      {
        "key": "critical",
        "name": "الحالات الحرجة والطوارئ",
        "numbers": [
          { "id": 1, "name": "الإسعاف", "number": "123", "alternative_number": null, "icon": "ambulance",
            "tags": ["immediate", "health"], "show_on_home": true, "home_label": "الإسعاف" }
        ]
      },
      {
        "key": "local_services",
        "name": "جهات قريبة منك – طوخ والقليوبية",
        "numbers": [
          { "id": 9, "name": "غرفة عمليات محافظة القليوبية", "number": "114", "alternative_number": "0133222979",
            "icon": "government", "tags": ["immediate", "local_services"], "show_on_home": false,
            "home_label": "غرفة عمليات محافظة القليوبية" }
        ]
      }
    ],
    "filters": [
      { "key": "immediate", "name": "طوارئ فورية" },
      { "key": "local_services", "name": "طوخ والقليوبية" },
      { "key": "health", "name": "الصحة" }
    ]
  }
}
```

| Field | Meaning |
|---|---|
| `categories` | the sections in a fixed order (`critical`, `local_services`, `utilities`, `other`); a section without numbers is left out. Numbers inside are in dashboard position order. |
| `filters` | the filter chips (`immediate`, `local_services`, `utilities`, `roads`, `health`) that match at least one number, in that order. "All" is the app's own chip. |
| `number`, `alternative_number` | digits only (a leading `+` kept); `alternative_number` is `null` without one. |
| `icon` | one of `phone ambulance police fire hospital station electricity government water gas sewage traffic highway child health support complaints telecom`. An icon the app does not know should show as `phone`, so new keys can be added later. |
| `home_label` | the short label for the Home shortcut, or the name when there is none. |

Section, filter and icon keys are fixed in `EmergencyNumber`; their Arabic names come from
`config/locales/ar.yml` (`emergency_numbers.*`). The numbers the Android app shipped with (#71) come
with the migration that added these fields (`db/seeds/emergency_numbers.yml`), since production does
not run the seeds.

**Caching:** `Cache-Control: public, max-age=300` and an ETag that changes when any number does (or a
section or filter name in a deploy), so a conditional request answers `304` until then. The app keeps
the last answer on the device: emergency numbers must work offline.

## `GET /me/summary`

**user.** How many of the user's own firms, articles and listings are in each state, for the
profile screen's "my stuff" counters.

```json
{
  "data": {
    "businesses": { "pending": 1, "published": 2, "rejected": 1, "suspended": 0, "total": 4 },
    "news":       { "pending": 2, "published": 5, "rejected": 0, "total": 7 },
    "listings":   { "pending": 1, "published": 3, "rejected": 0, "sold": 4, "expired": 1, "total": 9 }
  }
}
```

- businesses: `published` is `active`. `rejected` is a firm a reviewer rejected (suspended with
  a reason). `suspended` is one a moderator took down without a reason.
- news: by `review_status`. `published` is `approved`, which includes articles scheduled for a
  later `published_at`.
- listings: by `status`. `published` is `active`.

### Creating (unchanged endpoints)

The create endpoints already exist and are unchanged, apart from the new hours fields on firms:

| What | Endpoint | Starts as |
|---|---|---|
| business | `POST /firms` with `firm: { name, category_id, … }` | `pending` for an ordinary user; `active` for reviewers and subscribed firm admins |
| news / announcement / article | `POST /articles` with `article: { title, body, kind }`, `kind` = `news` (خبر), `announcement` (إعلان), `article` (مقال) | `review_status: "pending"` for an ordinary user; `approved` for reviewers and subscribed firm admins |
| listing | `POST /listings` (multipart `listing[…]`, `images[]`, see `docs/marketplace-api.md`) | always `pending` |

## Migrating the old free-text hours

`working_hours` stays as it is. A one-off task reads it into structured hours where it can:

```bash
bin/rails firms:parse_working_hours           # dry run: prints what it would do and the firms it can't read
bin/rails firms:parse_working_hours APPLY=1   # writes the hours
```

- It skips firms that already have structured hours or are marked 24h, so it is safe to re-run
  after admins fix some.
- It reads phrases like `من ٣ إلى ١٢` (15:00–00:00), `١٠ صباحاً إلى ١٠ مساءً`, `٩ص - ١١م`,
  `10:30 - 22:00`, `من ٩ إلى ١ ومن ٥ إلى ١٠` (two shifts), `… ما عدا الجمعة` / `الجمعة اجازة`
  (days off), and `٢٤ ساعة`.
- When there is no time-of-day word, an opening hour from 1 to 6 is read as afternoon. The closing
  hour is read as the first one at least three hours after opening.
- It gives up (and lists the firm) on hours that differ by day, on unknown words (`تقريباً`,
  `حسب الموسم`), and on notes such as `بالحجز المسبق`. An admin then sets those firms from
  `/admin/firms/:id/edit`, using the week table, the 24h box and the note field.
