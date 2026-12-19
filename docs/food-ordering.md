# Food ordering: the Aghour app and DorfSys

Epic #262. Decided 2026-12-17. This replaces the partner-API design (a backend
proxy with a partner key, last written up in #271), which was dropped before it shipped. What DorfSys agreed in that
review still holds where this document reuses it: the error codes, the menu and order shapes, `steps`,
E.164 phones, and what the customer may see of the driver.

The Aghour Android app talks to DorfSys directly. Our backend does three small things and nothing
else: it vouches for the signed-in user, receives order events, and turns them into pushes. It never
relays a menu, a cart or an order.

```
              guests and users: list, menu, status          signed-in users: order, my orders, driver
 Android ───────────────────────────────────────────► DorfSys ◄──────────────────────────────── Android
    │                                                    │                                    ▲
    │ POST /api/v1/dorfsys/token (signed-in only)        │ order events (signed webhook)      │ push
    ▼                                                    ▼                                    │
 Aghour backend ◄────────────────────────────────────────┘ ── Notifier (inbox + FCM) ─────────┘
```

## What the user sees

1. A **Food Delivery** tab in the bottom bar. Two flags, each the dashboard switch plus its audience
   (everyone, or a list of phones) at `/admin/feature_flags`:
   - `food_browsing` shows the tab, the restaurants and their menus (everyone, guests included).
   - `food_ordering` adds the cart, checkout and my orders (testers' phone numbers first, then
     everyone). Without it the menu says ordering is coming soon.

   Apps released before `food_browsing` know only `food_ordering`, and read it as "show the tab and
   allow ordering". So `food_ordering` keeps that meaning: never widen it to people who should only
   browse.
2. The tab lists the DorfSys restaurants that chose to appear in Aghour, open ones first.
3. A restaurant shows its menu: categories, items, sizes and extras (unavailable ones are left out).
4. The cart and checkout show every line, the fees and the total. **Placing an order needs an Aghour
   account**: a guest who taps "order" is sent to sign in, and comes back to the same cart.
5. The order arrives at the restaurant **waiting for confirmation** (`pending`). Staff accept or
   reject it; unanswered, it expires after 10 minutes. After that it follows the normal DorfSys
   flow: received → preparing → ready → out for delivery → delivered.
6. The user follows the order on an order screen, gets a push at each step, and while it is out for
   delivery sees the driver on a map until it arrives.
7. **My orders** lists the user's orders, on any phone they sign in on.

## Who decides what

| Decision | Where |
|---|---|
| Whether the tab shows | Aghour: `food_browsing` or `food_ordering`, worked out per caller (`GET /api/v1/app_config`, `/admin/feature_flags`) |
| Which DorfSys server the app talks to | Aghour: `dorfsys_api_url` in `app_config`, so it changes without an app release |
| Who may order | Aghour: only a signed-in user in the `food_ordering` audience can get a DorfSys token |
| Which restaurants are listed | DorfSys: online ordering on, plus the restaurant's "show in Aghour" switch |
| Menus, prices, opening hours, fees | DorfSys |
| Accept, reject, expiry, limits, block list | DorfSys |
| Push to the user's phone | Aghour, from DorfSys's events |

## Identity: the DorfSys token

Placing an order, listing my orders and seeing the driver need a **DorfSys token**: a short-lived
JWT our backend signs for the signed-in user. DorfSys checks it with our public key, so the two
systems share no secret for this.

```
POST /api/v1/dorfsys/token
Authorization: Bearer <the user's Aghour token>
```

```jsonc
// 201
{ "data": { "token": "eyJ…", "expires_at": "2026-12-17T14:15:00Z" } }
```

A guest token or no token gets `401 unauthorized`, so guests can browse but not order.

The token is ES256-signed, with a `kid` header so keys can rotate, and carries:

| Claim | Value |
|---|---|
| `iss` | `aghour` |
| `aud` | `dorfsys` |
| `sub` | The Aghour user id, as a string |
| `name` | The user's name |
| `phone` | The user's phone, as stored (digits and `+`) |
| `iat`, `exp` | Issued now, expires in 15 minutes |
| `jti` | Random, for logs |

The app gets a fresh token when it has none or the one it holds expires in under a minute, and sends
it to DorfSys as `Authorization: Bearer`. It is never stored beyond memory.

DorfSys holds our public keys in its config (`AGHOUR_TOKEN_PUBLIC_KEYS`, keyed by `kid`), checks
the signature, `iss`, `aud` and `exp` with 60 seconds of leeway, and refuses anything else with
`401 unauthorized`.

**What the token proves, and what it doesn't.** It proves the order comes from one Aghour account,
which DorfSys can limit and block. It does not prove the phone number: Aghour signs up with phone and
password and no one-time code. The restaurant still confirms every order, as for the web page.

## DorfSys routes the app uses

Everything except the restaurant list already exists (`/public/*`, DorfSys #159–#161). Request and
response bodies, error codes and the `Idempotency-Key` rules are DorfSys's, documented there; this
section lists only what the app relies on and what is new.

| Route | Token | Status | Does |
|---|---|---|---|
| `GET /aghour/restaurants` | none | **new** | Restaurants listed in Aghour |
| `GET /public/restaurants/{slug}` | none | exists | One restaurant: names, logo, hours, `open_now`, `accepting_orders`, fees |
| `GET /public/restaurants/{slug}/menu` | none | exists | The menu, 60 s cache with `ETag`; unavailable items, sizes and extras left out |
| `POST /aghour/restaurants/{slug}/orders` | required | **new** | Places a `pending` order for the token's user |
| `GET /aghour/me/orders` | required | **new** | The user's orders, newest first |
| `GET /aghour/orders/{tracking_token}` | required | **new** | One of the user's orders, the body of `GET /public/orders/{tracking_token}` |
| `GET /public/orders/{tracking_token}` | none | exists | One order: status, `steps`, items, totals, restaurant phone (not used by the app) |
| `POST /public/orders/{tracking_token}/cancel` | none | exists | Cancels while `pending` (`409 not_cancellable` after) |
| `GET /aghour/orders/{tracking_token}/tracking` | required | **new** | The driver's first name and latest position while the order is out for delivery |

### `GET /aghour/restaurants`

The restaurants with online ordering on and the **show in Aghour** switch on, open now first, then by
name. Each item has the fields of `GET /public/restaurants/{slug}` (`slug`, `name`, `name_ar`,
`logo_url`, `address`, `open_now`, `accepting_orders`, fees, `opening_hours`). Cached 60 s.
Not paginated: a village has tens of restaurants.

```jsonc
{ "restaurants": [ { "slug": "pizza-hawa", "name": "Pizza Hawa", "name_ar": "بيتزا هوا", "open_now": true, … } ] }
```

The switch is separate from online ordering because a restaurant may share its own order link
without wanting to sit next to its competitors in a directory (DorfSys customer-ordering open
question 6).

### `POST /aghour/restaurants/{slug}/orders`

The same body as the public route except the customer: DorfSys takes the name and phone from the
token, and the app sends only `delivery_address`, the optional `delivery_lat` / `delivery_lng`,
`notes` and `items`. The `Idempotency-Key` header is required, exactly as on the public route: a new
random key per order, the same key on every retry.

The response is the public route's (`tracking_token`, `status_url`), and the order is the same
`online` order with three differences:

- It records the Aghour user id (`orders.aghour_user_id`) and `channel: aghour`.
- Limits are **per Aghour user** instead of per IP: phones on mobile data share carrier IPs, so the
  per-IP limit would block a whole village at once. The per-phone limits (2 pending, 6 a day per
  restaurant) still apply.
- The restaurant sees an **Aghour** badge on it.

### `GET /aghour/me/orders`

The token user's orders across restaurants, newest first, 20 per page (`?before=<created_at>` for
more). Each item: `tracking_token`, `restaurant_slug`, `restaurant_name`, `status`, `cancel_reason`,
`total_cents`, `created_at`. Orders show here for 90 days.

```jsonc
{
  "orders": [ { "tracking_token": "…", "restaurant_slug": "pizza-hawa", "status": "delivered", … } ],
  "next_before": "2026-12-18T16:00:00Z"   // send as ?before= (URL-encoded) for the next page; null on the last
}
```

A token whose phone isn't an Egyptian mobile can't order: `POST /aghour/restaurants/{slug}/orders`
answers `422 invalid_request` with `details.fields: ["phone"]`, and the app sends the user to fix
the phone in their Aghour profile.

### `GET /aghour/orders/{tracking_token}`

The same body as `GET /public/orders/{tracking_token}`, for the token user's own order only (another
user's order answers `404`), for 90 days. The app opens orders with this route, because the public
link stops working 48 hours after an order ends; that rule is for forwarded links.

DorfSys stores only a hash of the tracking token today. The token is derived from the order's
`Idempotency-Key` and a server secret, so `GET /aghour/me/orders` can derive it again from the stored
key rather than store the token.

### `GET /aghour/orders/{tracking_token}/tracking`

The partner contract's tracking route (#271, dorfsys/dorfsys#224), with the user's
token in place of the partner key. Only for the token's own order (another user's order answers
`404`, like a wrong token), and only while it is `out_for_delivery`; at any other status it answers
`404 not_found`, so the app stops asking once the order is delivered.

```jsonc
{
  "data": {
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
- The app asks at most every 15 seconds, only while the map is on screen. DorfSys may cache the
  answer for 10 seconds.
- A driver can carry several orders of one restaurant at once; each of them shows the same driver.
- This route needs the user's token, not just the tracking token, because the tracking link gets
  forwarded and a driver's position must not travel with it.

## Status updates

- **While the order screen is open,** the app polls `GET /aghour/orders/{tracking_token}` every 20
  seconds and stops at `delivered` or `cancelled`.
- **Otherwise, push.** DorfSys posts every status change of an Aghour order to our backend, which
  writes an inbox row and pushes to the user's devices through `Notifier.notify`. DorfSys never sees
  Firebase or device tokens.

```
POST /api/v1/dorfsys/events
X-Dorfsys-Signature: t=1734444130,v1=<hex HMAC-SHA256 of "t.body" with DORFSYS_WEBHOOK_SECRET>
```

```jsonc
{
  "id": "evt_01JF…",                 // unique; our dedupe_key
  "type": "order.status_changed",
  "occurred_at": "2026-12-17T14:02:10Z",
  "aghour_user_id": "123",
  "order": {
    "tracking_token": "…",
    "restaurant_name": "مطعم أبو علي",
    "status": "out_for_delivery",
    "cancel_reason": null           // rejected | customer_cancelled | expired | staff_cancelled
  }
}
```

- We refuse a bad signature or a timestamp more than 5 minutes off with `401`, and answer `200` to
  anything else we accept, including an unknown user (deleted account) or an event we already have.
- DorfSys keeps events in an outbox and retries with backoff for 24 hours, so a deploy on our side
  loses nothing. Events can arrive twice or out of order; the push says the status in the event, and
  the app shows what `GET /aghour/orders/{tracking_token}` says.
- Pushes go out for `received` (accepted), `out_for_delivery`, `delivered` and `cancelled` (with the
  reason: rejected, expired, cancelled by the user, or by the restaurant after accepting). `preparing`
  and `ready` update the inbox only. Each is a `food_order_status` notification, deduped by the event
  `id`; a status or type we don't know is accepted and ignored, and a signed body we can't read is
  `400`. The destination is a new screen,
  `food_order`, with `id` the tracking token (`docs/push-notifications.md`).

## Errors

DorfSys answers `{ "error": { "code", "message", "details" } }` with the codes in its
`public_errors.go`: `invalid_request`, `not_found`, `not_cancellable`, `restaurant_closed`,
`not_accepting` (also a blocked number, on purpose), `item_unavailable` (`details.items`),
`invalid_options`, `cart_too_large`, `rate_limited` (`Retry-After`). New: `unauthorized` (a missing
or bad DorfSys token: get a new one and retry once). `message` is Arabic and safe to show; the app
branches on `code`. Phones come back in E.164 (`+2010…`).

## Work list

| Where | Issue | Work |
|---|---|---|
| Aghour backend | replaces #263 | `POST /api/v1/dorfsys/token`, signing key in a secret, `dorfsys_api_url` in `app_config`; remove the partner client (#270) and the partner contract |
| Aghour backend | replaces #264, #265 | `POST /api/v1/dorfsys/events`: signature, dedupe, `Notifier.notify` with the `food_order` screen |
| Aghour backend | close #274 | No tracking proxy: the app asks DorfSys |
| DorfSys | replaces #202, #204 | Aghour token verification; the show-in-Aghour switch; `GET /aghour/restaurants`; `POST /aghour/restaurants/{slug}/orders` with per-user limits; `GET /aghour/me/orders`; `GET /aghour/orders/{token}` |
| DorfSys | #205, reworded | Order events for Aghour orders: outbox, signature, retries |
| DorfSys | #224, reworded | `GET /aghour/orders/{token}/tracking`, for the token's user |
| DorfSys | #206 | The Aghour badge on orders and the show-in-Aghour switch, in the restaurant app and the console |
| Android | android#73 | The tab, the restaurant list, the menu, the cart |
| Android | android#74 | Checkout with the sign-in gate, address and pin, the DorfSys token, placing the order |
| Android | android#75 | My orders, the order screen and timeline, cancel, the `food_order` push |
| Android | android#77 | The live driver map |

## Map

The driver map uses the **Google Maps SDK for Android**: its mobile dynamic maps carry no per-load
charge, though the API key needs a Google Cloud project with billing enabled. Restrict the key to the
app's package and signing certificate. If that stops being free, fall back to OpenStreetMap
(osmdroid) while traffic is low; OpenStreetMap's own tile servers forbid heavy use, so a busier app
would need a paid tile provider.

## Later

- **Verified users.** Put the Aghour verified badge (`users.verified`) into the DorfSys token as a
  claim, so a restaurant can skip the confirmation call for verified users. Not in the first version.
