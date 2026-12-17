# DorfSys partner API: the contract

> **Superseded (2026-12-17)** by [`food-ordering.md`](food-ordering.md): the Android app talks to
> DorfSys directly, and the backend proxy described here will not be built. Kept until the cleanup
> that removes the partner client, because `FakeDorfsys` still follows it.

How village-platform (the **partner**, "Aghour") orders from DorfSys restaurants on its users' behalf.
Epic: #262. DorfSys side: dorfsys/dorfsys#202 (partners, keys, opt-in), #204 (menu, orders),
#205 (webhooks). Our side: #263 (client, menu), #264 (orders), #265 (webhooks, push).

**Status: agreed with DorfSys (2026-12-17).** DorfSys has not built the `/partner/v1` routes yet
(dorfsys/dorfsys#202, #204, #205), but its public ordering routes (dorfsys/dorfsys#223) already use
this document's error codes, menu and order shapes, so the partner routes reuse them.
`FakeDorfsys` (`spec/support/fake_dorfsys.rb`) follows this document, so both sides build against
it. A change here is a change to both apps: agree it with DorfSys first. The additions this document
made to the DorfSys issues are confirmed in [Additions to the DorfSys issues](#additions-to-the-dorfsys-issues).

## Basics

- **Base URL:** `DORFSYS_API_URL` (e.g. `https://api.dorfsys.com`, staging `https://staging-api.dorfsys.com`).
  Every route below sits under `/partner/v1`.
- **Auth:** `Authorization: Bearer <DORFSYS_PARTNER_KEY>`. The key identifies the partner, never a
  person. An unknown or revoked key answers `401`. A partner can hold two keys at once for rotation.
- **Scope:** a partner sees only restaurants that opted in to it (`restaurant_partners.enabled`). Any
  other restaurant, and any order that isn't the partner's, answers `404`, so the answer never shows
  that one exists.
- **Money** is in piastres (integer `*_cents`, EGP × 100). DorfSys prices everything; any price a
  partner sends is ignored.
- **Times** are RFC 3339 with an offset.
- **Bodies** are JSON (`Content-Type: application/json`).

### Errors

```jsonc
{ "error": { "code": "restaurant_closed", "message": "المطعم مغلق الآن", "details": { … } } }
```

`message` is plain (Egyptian) Arabic, fit to show a customer. `code` is stable and is what the partner maps;
`details` is optional.

| HTTP | `code` | When |
|---|---|---|
| 400 | `invalid_request` | Malformed body, missing field, bad phone. `details.fields` names them. |
| 401 | `unauthorized` | Missing, unknown or revoked key. |
| 404 | `not_found` | Unknown restaurant or order, or one outside the partner's scope. |
| 409 | `not_cancellable` | Cancel after the restaurant accepted the order. |
| 422 | `restaurant_closed` | Closed by its opening hours. |
| 422 | `not_accepting` | Ordering switched off for this partner, the restaurant suspended, **or the customer's number blocked**: one generic answer, so nobody learns they were blocked. |
| 422 | `item_unavailable` | An item, size or extra that is unavailable or not on this menu. `details.items` lists the `menu_item_id`s. |
| 422 | `invalid_options` | A size missing for an item with sizes, or not this item's; a required extras group left empty; or more choices than `max_choices`. `details.items` lists the `menu_item_id`s. |
| 422 | `cart_too_large` | Over 30 items or over 5,000 EGP. |
| 429 | `rate_limited` | Over a limit (see [Limits](#limits)). Carries `Retry-After` (seconds). |
| 5xx | — | Retry later. |

## Restaurants

### `GET /partner/v1/restaurants`

Every restaurant opted in to the partner, whether or not it is open. The partner links its own
listings to them by `slug`, and reads `accepting_orders` to show or hide its order button.

```jsonc
{
  "data": [
    {
      "slug": "abu-ali",
      "name": "Abu Ali",
      "name_ar": "أبو علي",
      "logo_url": "https://…",            // null without a logo
      "contact_phone": "+201012345678",   // E.164, as DorfSys stores every phone
      "opening_hours": { "sat": [ { "open": "12:00", "close": "02:00" } ], "sun": [] },
      "open_now": true,
      "accepting_orders": true,           // opted in, not suspended, set up, and open now
      "delivery_fee_cents": 1000,
      "service_fee_cents": 0
    }
  ]
}
```

`opening_hours` is DorfSys's `domain.OpeningHours`: day keys `sat`…`fri`, local Cairo times, and a
`close` before `open` means after midnight. Not paginated (a partner has tens of restaurants, not
thousands).

### `GET /partner/v1/restaurants/{slug}/menu`

Categories in menu order, each with its **available** items. Unavailable sizes and extras are left
out too. Answers with an `ETag` and `Cache-Control: max-age=60`, and `304` to a matching
`If-None-Match`.

```jsonc
{
  "data": {
    "restaurant_slug": "abu-ali",
    "categories": [
      {
        "id": 3,
        "name": "ساندوتشات",
        "items": [
          {
            "id": 41,
            "name": "شاورما فراخ",
            "description": "",
            "price_cents": 4500,          // with sizes: the cheapest size's price
            "photo_url": null,
            "variants": [                 // sizes priced as a whole; [] for none. With any, one is required.
              { "id": 7, "name": "Large", "name_ar": "كبير", "price_cents": 6000 }
            ],
            "option_groups": [            // extras; [] for none
              {
                "id": 12,
                "name": "إضافات",
                "required": false,
                "max_choices": 3,
                "options": [ { "id": 90, "name": "جبنة", "price_delta_cents": 500 } ]
              }
            ]
          }
        ]
      }
    ]
  }
}
```

The item fields are DorfSys's existing menu item (`backend/internal/api/menu.go`), less
`is_available` (always true here) and `category_id` (implied by nesting).

## Orders

### `POST /partner/v1/restaurants/{slug}/orders`

Header `Idempotency-Key: <partner order ref>` is required. A retry with the same key, for 24 hours,
returns the first order with `200` and never creates a second one. A different body with a used key
answers `422 invalid_request`.

```jsonc
{
  "partner_order_ref": "8f0c…",             // the partner's own id for the order; equals the Idempotency-Key
  "external_user_id": "1234",               // the partner's user id; limits are counted per user
  "customer_name": "أحمد",
  "customer_phone": "01012345678",          // Egyptian mobile, any spelling DorfSys normalizes
  "delivery_address": "شارع المدرسة، بجوار المسجد",
  "delivery_lat": 30.123,                   // optional pin, both or neither
  "delivery_lng": 31.456,
  "notes": "",
  "items": [
    { "menu_item_id": 41, "variant_id": 7, "option_ids": [ 90 ], "quantity": 2 }
  ]
}
```

Answers `201` with the [order](#order-object). The order starts `pending`, with `source=partner`,
and the restaurant's owners and staff are notified.

### `GET /partner/v1/orders/{id}`

The [order](#order-object). Used by the partner's reconcile job when a webhook may have been lost.

### `POST /partner/v1/orders/{id}/cancel`

Only while `pending` (the customer changed their mind before the restaurant accepted). Answers
`200` with the order, now `cancelled` with `cancel_reason: "customer_cancelled"`. Later, `409
not_cancellable`: the customer calls the restaurant. Cancelling a cancelled order answers `200`
again.

### `GET /partner/v1/orders/{id}/tracking`

Where the driver is, so the customer can watch their order arrive. Only while the order is
`out_for_delivery`; at any other status it answers `404 not_found`, so the partner stops asking once
the order is delivered.

```jsonc
{
  "data": {
    "order_id": 9876,
    "status": "out_for_delivery",
    "driver": { "first_name": "محمود" },
    "position": {                          // null when the driver has sent no fix in the last 5 minutes
      "lat": 30.29912,
      "lng": 31.14703,
      "recorded_at": "2026-12-17T19:31:05+02:00"
    },
    "distance_m": 420                      // straight line to the delivery pin; null without a pin or position
  }
}
```

- The customer sees the driver's **first name and latest position only**: no last name, phone,
  photo, vehicle or route history, and nothing before the order goes out. The customer calls the
  restaurant, never the driver.
- Positions arrive from the driver app every few seconds. Ask at most every 15 seconds per order;
  DorfSys may cache the answer for 10 seconds and counts these calls in the partner's request rate.
- A driver can carry several orders of one restaurant at once; every one of them shows the same
  driver.

### Order object

```jsonc
{
  "data": {
    "id": 9876,
    "partner_order_ref": "8f0c…",
    "restaurant_slug": "abu-ali",
    "status": "pending",
    "cancel_reason": null,
    "items": [
      {
        "menu_item_id": 41,
        "name": "شاورما فراخ",
        "quantity": 2,
        "unit_price_cents": 6500,           // the size's price plus its extras
        "variant": { "id": 7, "name": "Large", "name_ar": "كبير" },
        "options": [ { "menu_option_id": 90, "group_name": "إضافات", "name": "جبنة", "price_delta_cents": 500 } ]
      }
    ],
    "subtotal_cents": 13000,
    "delivery_fee_cents": 1000,
    "service_fee_cents": 0,
    "total_cents": 14000,
    "created_at": "2026-12-17T19:02:11+02:00",
    "steps": {                               // the time each status was reached; null until then
      "pending": "2026-12-17T19:02:11+02:00",
      "received": null,
      "preparing": null,
      "ready": null,
      "out_for_delivery": null,
      "delivered": null,
      "cancelled": null
    }
  }
}
```

Never includes driver details (the [tracking route](#get-partnerv1ordersidtracking) is the only place
a driver appears), staff names, or other customers' data.

**Statuses:** `pending` (waiting for the restaurant) → `received` (accepted) → `preparing` → `ready` →
`out_for_delivery` → `delivered`; `cancelled` from `pending`, or by staff until `out_for_delivery`.
A partner must treat a status it does not know as "in progress" and not fail.

**`cancel_reason`:** `rejected` (the restaurant declined), `expired` (not accepted within
`ONLINE_ORDER_ACCEPT_MINUTES`, default 10), `customer_cancelled`, `staff_cancelled`. Unknown values
mean "cancelled".

## Limits

Counted per `(partner, external_user_id)`, not per IP (many phones share a carrier IP):

- at most 2 `pending` orders per restaurant at once;
- at most 6 orders a day per restaurant;
- the cart caps (30 items, 5,000 EGP), answered with `cart_too_large`;
- a total request rate per partner, set by DorfSys.

Over a limit answers `429 rate_limited` with `Retry-After`.

## Webhooks

Specified by dorfsys/dorfsys#205; summarized here so the partner side (#265) is complete.

DorfSys POSTs every status change of a partner's order to the partner's webhook URL:

```jsonc
{
  "event_id": "evt_…",
  "type": "order.status_changed",
  "order_id": 9876,
  "partner_order_ref": "8f0c…",
  "status": "received",
  "cancel_reason": null,
  "occurred_at": "2026-12-17T19:04:40+02:00"
}
```

- Headers: `X-DorfSys-Event-Id`, and `X-DorfSys-Signature: t=<unix seconds>,v1=<hex hmac-sha256>`, the
  HMAC of `"<t>.<raw body>"` with the partner's webhook secret (`DORFSYS_WEBHOOK_SECRET` on our side).
- The partner verifies with a constant-time compare, refuses a `t` more than 5 minutes off, and
  answers `2xx` quickly; anything else is retried with backoff for 24 hours.
- Delivery is at least once: the partner ignores an `event_id` it has already applied.
- Events for one order arrive in order. The partner still never moves an order backwards (a stale
  event can follow a reconcile).

## Additions to the DorfSys issues

Things this document specifies that dorfsys/dorfsys#202, #204 and #205 leave open. DorfSys confirmed all seven on 2026-12-17, and dorfsys/dorfsys#223 implements 1, 2, 4, 5 (as the
public order status), 6 and 7 on the public routes:

1. **`code` in the error body.** DorfSys errors today carry only `message`. The codes and their
   HTTP statuses are the table above; `not_accepting` deliberately covers the block list.
2. **Fees on the restaurant** (`delivery_fee_cents`, `service_fee_cents`), as in #160, so checkout
   can show a total before placing.
3. **`partner_order_ref` in the request body,** equal to the `Idempotency-Key`, and echoed in the
   order and the webhook. #204 stores it but doesn't say where it comes from.
4. **The pin as `delivery_lat` / `delivery_lng`,** matching staff orders, rather than a `delivery` object.
5. **`steps`** in the order object for "the time of each step".
6. **`409 not_cancellable`** for a late cancel, and an idempotent cancel of a cancelled order.
7. **The menu omits unavailable items, sizes and extras,** and drops `is_available`.
8. **Driver tracking** (`GET /partner/v1/orders/{id}/tracking`), added 2026-12-17 with DorfSys's
   agreement: the driver's first name and position while the order is out for delivery. Tracked in
   dorfsys/dorfsys#224, #274 and Village-Platform/android#77. The epic's "out of scope" no longer lists it.

### Notes from the DorfSys review

- **Phone numbers** come back in E.164 (`+2010…`). Send them in any spelling; DorfSys normalizes.
- **Switched off for this partner** answers `422 not_accepting` on the partner routes, as above. The
  public routes (the DorfSys order page) answer a switched-off or suspended restaurant with the same
  `404` as an unknown one instead, so a hidden restaurant can't be found by its link.
- **A size** that is missing, or not the item's, is `invalid_options`; one that is switched off is
  `item_unavailable`.
