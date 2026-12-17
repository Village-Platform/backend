# Food ordering API (for the Android app)

What the backend gives the app for ordering food from restaurants on DorfSys (epic #262). Paths are
under `/api/v1`, and every call carries `Authorization: Bearer <token>`, a user's token or a guest
token. The app talks only to this backend; it never calls DorfSys.

| Piece | Status | App ticket |
|---|---|---|
| `ordering` in the firm JSON, `GET /firms/:id/menu` | this document (#263) | android#73 |
| placing, listing, showing and cancelling orders (`/firms/:id/food_orders`, `/food_orders`) | coming (#264) | android#74, android#75 |
| status pushes (`food_order` destination) | coming (#265) | android#75 |

Nothing here renames or removes a field: app versions without food ordering ignore `ordering`.

## The `food_ordering` flag

`GET /app_config` → `features.food_ordering` (`false` until a super admin turns it on). While it is
off, hide everything in this document. The backend enforces it too: with the flag off every firm's
`ordering.available` is `false` and every menu answers `404`.

## `ordering` in the firm JSON

Every firm endpoint (`/firms`, `/firms/:id`, `/categories/:id/firms`, the featured firms in `/home`)
has:

```jsonc
"ordering": { "available": true, "open_now": true }
```

| `available` | `open_now` | Meaning | Firm screen |
|---|---|---|---|
| `true` | `true` | Takes orders now | "اطلب أونلاين" button |
| `false` | `false` | On DorfSys, closed now | "مغلق الآن" (the menu still opens) |
| `false` | `true` | On DorfSys, open, but not taking orders right now (paused by the restaurant) | nothing |
| `false` | `null` | Doesn't take orders through the app | nothing, as today |

The firm's own `is_open_now` is from its hours on our side; for ordering, go by `ordering`. Values
can be up to a minute old (the backend caches DorfSys's list for 60 seconds, and `/home` caches
its featured firms for 60 seconds), so the server's answer when the order is placed is final.

## `GET /firms/:id/menu`

Guests may open it; placing an order needs sign-in (#264). Answers `404 not_found` unless the firm
orders through DorfSys (`ordering.open_now` not `null`), whether or not it is open now.

```jsonc
{
  "data": {
    "firm_id": 12,
    "open_now": true,
    "accepting_orders": true,          // same as ordering.available: whether checkout can go ahead
    "delivery_fee_cents": 1000,        // null when DorfSys didn't say
    "service_fee_cents": 0,
    "categories": [                    // in menu order: tabs or sticky headers
      {
        "id": 3,
        "name": "ساندوتشات",
        "items": [
          {
            "id": 41,
            "name": "شاورما فراخ",
            "description": "",
            "price_cents": 4500,       // with sizes: the cheapest size's price ("from 45 ج.م")
            "photo_url": null,         // an absolute URL, or null
            "is_available": true,      // false: grey it out, it can't be added
            "variants": [              // sizes; [] for none. With any, the customer must pick one,
                                       // and its price replaces price_cents
              { "id": 6, "name": "Regular", "name_ar": "عادي", "price_cents": 4500, "is_available": true },
              { "id": 7, "name": "Large", "name_ar": "كبير", "price_cents": 6000, "is_available": false }
            ],
            "option_groups": [         // extras; [] for none
              {
                "id": 12,
                "name": "إضافات",
                "required": true,      // at least one option must be picked
                "max_choices": 3,      // "pick up to 3"
                "options": [
                  { "id": 90, "name": "جبنة", "price_delta_cents": 500, "is_available": true }
                ]
              }
            ]
          }
        ]
      }
    ]
  }
}
```

- **Money** is in piastres: `4500` is 45 ج.م. A line's price is the chosen size's `price_cents` (or
  the item's, without sizes) plus each chosen option's `price_delta_cents`, times the quantity. The
  cart's total is an estimate: the server prices the order when it is placed, and its total is
  final.
- **Names:** show `name_ar` for sizes (falling back to `name` when it is blank); items, categories,
  extra groups and options have one `name`, already in the restaurant's language.
- **Unavailable** items, sizes and extras come with `is_available: false`: show them greyed out and
  don't let them be chosen. One can become unavailable after it went into the cart; the order is
  then refused with `item_unavailable` (#264) naming it.
- **Ids** (`items[].id`, `variants[].id`, `options[].id`) are what the order sends back (#264).
- **Caching:** the answer has an `ETag` and `Cache-Control: private, max-age=60`. Send
  `If-None-Match` with the last `ETag` to get `304 Not Modified` when nothing changed.

### Errors

The usual envelope, `{ "error": { "code", "message", "details" } }`, with `message` in Arabic and
fit to show:

| HTTP | `code` | When | App |
|---|---|---|---|
| 404 | `not_found` | The firm doesn't order through the app, the flag is off, or DorfSys can't be reached at all | Back to the firm screen; refresh the firm |
| 503 | `ordering_unavailable` | The restaurant is listed but its menu can't be read right now | Error state with retry |
| 401 | `unauthorized` | No token, with tokens required | Get a guest token and retry once, as elsewhere |
