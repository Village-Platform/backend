# Aghour Services API — أجهور الكبرى

JSON API and admin dashboard (Rails 8.1, PostgreSQL) for the village services app of Aghour Al Kubra.
Two clients use the same API (`/api/v1`):

- [`aghour-android`](https://github.com/Village-Platform/aghour-android): the native Android app.
- [`pwa`](https://github.com/Village-Platform/pwa): the web app, installed from Safari on iPhone
  (live at https://village-platform.github.io/pwa/).

Kept simple on purpose; extend step by step. Push contract with the apps: [`docs/push-notifications.md`](docs/push-notifications.md).

## Stack

- Ruby 4.0.10 (`.ruby-version`), Rails 8.1, PostgreSQL 16
- Auth: `has_secure_password` (bcrypt) + JWT bearer tokens (30 days), guest tokens for signed-out installs
- Authorization: Pundit
- Admin dashboard: server-rendered ERB at `/admin`, Tailwind 4, Arabic, right-to-left, light and dark themes
- Background jobs: Solid Queue (in the primary database, run inside Puma)
- Push: Firebase Cloud Messaging (apps and the dashboard's own web push)
- Files: Active Storage (`storage/` locally, PostgreSQL in production)
- Soft delete: `acts_as_paranoid` on users, firms and articles
- Observability: OpenTelemetry metrics and traces (off unless `OTEL_EXPORTER_OTLP_ENDPOINT` is set)
- Tests: RSpec + FactoryBot (mostly request specs)
- Locale: Arabic

## Setup

```bash
cp .env.example .env            # defaults match docker-compose.yml (PostgreSQL on host port 5434)
docker compose up -d db         # or use your local PostgreSQL
bin/setup --skip-server         # bundle install + db:prepare
bin/rails db:seed
bin/rails s                     # http://localhost:3000
bin/rails tailwindcss:watch     # beside the server, when you change dashboard views
bundle exec rake parallel:create parallel:load_schema
bundle exec rake parallel:spec
```

`make test` uses four workers by default. Override it with
`PARALLEL_TEST_PROCESSORS=8 make test` or run `make test-serial` when a serial run is needed.

The `Makefile` has shortcuts for the same commands; `make` alone lists them:

| Target                                                         | Does                                                                       |
| -------------------------------------------------------------- | -------------------------------------------------------------------------- |
| `make build`                                                   | Start PostgreSQL, install gems, prepare the database                       |
| `make seed`                                                    | `bin/rails db:seed`                                                        |
| `make up`                                                      | `bin/rails s` on `0.0.0.0:5000` (reachable from a phone on the same Wi-Fi) |
| `make css`                                                     | Rebuild the dashboard CSS on change                                        |
| `make test` / `make test-serial`                               | Parallel RSpec / serial RSpec                                              |
| `make lint` / `make security`                                  | RuboCop / Brakeman                                                         |
| `make check`                                                   | All three                                                                  |
| `make deploy`, `make deploy-status`, `make rollback SHA=<sha>` | See Deploy                                                                 |
| `make logs`, `make console`                                    | Production web logs / Rails console over SSH (`DEPLOY_HOST` in `.env`)     |

Seeded super admin: `SUPER_ADMIN_PHONE` / `SUPER_ADMIN_PASSWORD` from `.env`.

### Seed data

`db/seeds.rb` is safe to run in every environment, and running it again creates nothing new:

- The super admin.
- 12 categories, each with its default icon image (`db/seeds/category_icons/`).
- A welcome article.
- The push topics `all` and `news`.

In development (or anywhere with `SEED_DEMO=1`) it also loads `db/seeds/demo.rb`, which imports the
79 real Aghour Al Kubra places in `db/seeds/aghour_al_kubra_places.json` as active firms owned by the
super admin. It creates no users or articles. Running it again updates the matching
places.

To start fresh: `bin/rails db:reset` (drops and recreates the development database, then seeds).

## Roles

| Role          | Can do                                                                                                                                                                                           |
| ------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `user`        | Browse. Default on register. Submits firms and articles **for review** (at most 3 of each waiting); an approved firm shows at once.                                                              |
| `firm_admin`  | Owns firms. Submits firms and articles **for review** like a `user`, with no limit on how many wait; an approved firm or article stays approved when edited.                                     |
| `admin`       | Publishes directly with no quota (own firms always visible). Reviews submissions: approve / reject in the API and on the dashboard's firm and article pages, nothing else there.                 |
| `super_admin` | Everything: categories, news, approve firms, change roles, push campaigns, feature flags.                                                                                                        |

Who publishes directly is one predicate, `User#can_publish_directly?`. The client never asks for a
status: the server decides from the author. Super admins (not admins) get an inbox row and a push
(`screen` `firm` / `article`) for each submission; authors get one when it is approved or rejected.

## Endpoints (`/api/v1`)

Every call sends `Authorization: Bearer <token>`: the user's token, or for someone not signed in a
guest token from `POST /auth/guest`. "public" below means any token, guest or user. A guest token
names no user, so endpoints marked "user" still answer 401 with it. Only `/auth/*`, `/app_config`
and `/categories/:id/icon` work with no token at all.

Enforcement is behind `API_TOKEN_REQUIRED=1`. Until it is set, calls without a token are still
served (app versions that predate guest tokens) and counted in `aghour.auth.tokenless_requests`
with `result=allowed`. Production sets it (`deploy/k8s/config.yaml`); `.env.example` leaves it off
for local work.

The apps: get a guest token on first launch if there is no user token, keep it, and on a 401 from a
public endpoint fetch a new guest token and retry once. After logout, switch back to the guest
token. Both kinds last 30 days. A client may send `X-App-Version` and `X-App-Platform`
(`android` / `ios`) to feed the per-version request metrics; the PWA does, the Android app not yet.

| Method            | Path                                                                                                                   | Auth                                                                                                                                                                                                                                                                                                                                      |
| ----------------- | ---------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| POST              | `/auth/guest`                                                                                                          | none — `{ data: { token } }`, 30 per minute per IP                                                                                                                                                                                                                                                                                        |
| POST              | `/auth/register`                                                                                                       | none                                                                                                                                                                                                                                                                                                                                      |
| POST              | `/auth/login`                                                                                                          | none                                                                                                                                                                                                                                                                                                                                      |
| GET/PATCH         | `/me`                                                                                                                  | user — PATCH `user: { name, email }` (empty email clears it); a new `phone` or `password` (+ `password_confirmation`) also needs `current_password` (422 `invalid_password` otherwise), and a new password answers with a fresh token in `meta.token` (every older token is revoked); user JSON has `avatar_url` (null without a picture) |
| DELETE            | `/me` (`password`)                                                                                                     | user — deletes the account (see Account deletion); 422 `invalid_password`, 403 for a super admin; answers 204                                                                                                                                                                                                                             |
| POST              | `/dorfsys/token`                                                                                                       | user — `{ data: { token, expires_at } }`: the 15-minute token the app shows DorfSys to order food (`docs/food-ordering.md`); guests get 401, a user outside the `food_ordering` audience 403 `feature_unavailable`, 30 per minute, 503 `ordering_unavailable` without a signing key                                                                                                                              |
| POST              | `/dorfsys/events`                                                                                                      | none — order events from DorfSys, trusted by their `X-Dorfsys-Signature` (`DORFSYS_WEBHOOK_SECRET`); 200 for anything accepted (repeats and unknown users too), 401 for a bad or stale signature; tells the user (`food_order_status`, `docs/food-ordering.md`)                                                                           |
| PUT/DELETE        | `/me/avatar`                                                                                                           | user — multipart `avatar`, PNG/JPEG/WEBP up to 2MB; answers with the user                                                                                                                                                                                                                                                                 |
| GET               | `/categories`, `/categories/:id`                                                                                       | public                                                                                                                                                                                                                                                                                                                                    |
| POST/PATCH/DELETE | `/categories[/:id]`                                                                                                    | super_admin                                                                                                                                                                                                                                                                                                                               |
| GET               | `/categories/:id/firms`                                                                                                | public                                                                                                                                                                                                                                                                                                                                    |
| GET               | `/categories/:id/icon?v=`                                                                                              | none — category image; use the `icon_url` from the JSON (cached 1 year per version)                                                                                                                                                                                                                                                       |
| GET               | `/home`                                                                                                                | public — the home screen in one call (user, categories, latest news, new in market, featured firms, emergency numbers); shared sections cached 60s. `docs/home-discover-api.md`                                                                                                                                                           |
| GET               | `/emergency_numbers`                                                                                                   | public — the emergency directory: sections (`critical`, `local_services`, `utilities`, `other`) with their numbers (`icon`, `tags`, `alternative_number`, `show_on_home`, `home_label`) and the filter chips in use; managed at `/admin/emergency_numbers`; cached 5 min with an ETag. `docs/home-discover-api.md` |
| GET               | `/me/summary`                                                                                                          | user — counts of your firms, articles and listings by state                                                                                                                                                                                                                                                                               |
| GET               | `/firms?category_id=&q=&mine=true&review=pending&open_now=true&featured=true&min_lat=&max_lat=&min_lng=&max_lng=`      | public — lists only visible (`active`) firms, for every role; `mine=true` lists all of your own; `review=pending` (admin, super_admin) lists the firms waiting for review; `q` ignores Arabic spelling differences; firm JSON has structured `hours`, `is_open_now`, `status_text`, `verified` (super admins grant it); a list narrowed to categories (`category_id`, `f[category_id_in]`, the nested route) puts firms with an active ad first and marks them `advertised` (`docs/home-discover-api.md`)                          |
| GET               | `/firms/:id`                                                                                                           | public — visible firms; owners, admins and the super admin can also open pending / suspended ones                                                                                                                                                                                                                                         |
| POST              | `/firms`                                                                                                               | user — `active` or `pending` by role (see Roles); accepts `phone`, `whatsapp` and optional HTTPS `facebook_url` on `facebook.com` or its subdomains; `403 too_many_pending` past the review cap (normal users); takes `hours` / `same_hours` / `is_24h` / `hours_note`                                  |
| PATCH/DELETE      | `/firms/:id`                                                                                                           | owner / super_admin — edits accept `phone`, `whatsapp` and optional HTTPS `facebook_url` on `facebook.com` or its subdomains; an owner's edit of a rejected firm sends it back to `pending`, an active firm stays active; firm JSON has `rejection_reason` and `can: { update, destroy, moderate, review }`          |
| POST/DELETE       | `/firms/:id/attachments`, `/firms/:id/attachments/:attachment_id`                                                      | owner / super_admin — one image per request (multipart `file`, PNG/JPEG/WEBP up to 4MB), at most 5; a new image is an edit (same re-review rule); answers with the firm, whose JSON has `attachments: [{ id, url, content_type }]`                                                                                                        |
| PATCH             | `/firms/:id/approve`, `/firms/:id/reject` (`reason`)                                                                   | admin, super_admin — `422 already_reviewed` when it is not waiting; a rejected firm is `suspended` with `rejection_reason`                                                                                                                                                                                                                |
| GET               | `/articles?kind=news&mine=true&review=pending`, `/articles/:id`                                                        | public — published articles; authors see their own (any state), reviewers every article                                                                                                                                                                                                                                                   |
| POST              | `/articles`                                                                                                            | user — `review_status` `approved` or `pending` by role; `403 too_many_pending`                                                                                                                                                                                                                                                            |
| PATCH/DELETE      | `/articles/:id`                                                                                                        | author / super_admin — same re-review rule as firms; article JSON has `review_status`, `rejection_reason`, `can: { update, destroy, review, favorite, react, comment }`; `title` is optional                                                                                                                                                                                             |
| POST/DELETE       | `/articles/:id/attachments`, `/articles/:id/attachments/:attachment_id`                                                | author / super_admin — same as firm attachments                                                                                                                                                                                                                                                                                           |
| PATCH             | `/articles/:id/approve`, `/articles/:id/reject` (`reason`)                                                             | admin, super_admin — approving publishes now if no `published_at` was set                                                                                                                                                                                                                                                                 |
| POST/DELETE | `/listings/:id/favorite`, `/firms/:id/favorite`, `/articles/:id/favorite`; GET `/me/favorites` (listings), `/me/favorites/firms`, `/me/favorites/articles` | user — 30 per minute; one polymorphic `favorites` table (`Favoritable`); firm and article JSON carry `is_favorite` and `can.favorite` |
| PUT/DELETE | `/articles/:id/reaction` (`kind`: like / love / pray) | user, published articles only — one per user, 60 per minute; one polymorphic `reactions` table (`Reactable`), ready for firms and listings; article JSON carries `reactions`, `reactions_count`, `my_reaction`, `comments_count`, `can.react` / `can.comment` |
| GET/POST | `/articles/:id/comments` (`body`, ≤ 1000) | GET public (oldest first, 30 per page); POST user on published articles, 10 per minute; one polymorphic `comments` table (`Commentable`), ready for firms and listings |
| PATCH/DELETE | `/articles/:id/comments/:comment_id` | PATCH the comment's author, DELETE its author or a reviewer (soft delete); each comment has `can: { update, destroy }` |
| GET               | `/listing_categories`, `/listings?category_id=&q=&condition=&price_type=&min_price=&max_price=&sort=`, `/listings/:id` | public — the marketplace; the seller's phone only in details, and only for a user. Full contract: `docs/marketplace-api.md`                                                                                                                                                                                                               |
| POST              | `/listings` (multipart `listing[...]`, `images[]`)                                                                     | user — always `pending`; `403 listing_limit_reached` / `listing_daily_limit`                                                                                                                                                                                                                                                              |
| GET/PUT/DELETE    | `/me/listings[/:id]`, POST `/me/listings/:id/sold`, `/me/listings/:id/renew`, `/me/listings/:id/rented`, `/me/listings/:id/available` | user (own); rented / available (متاحة تاني) for rent listings                                                                                                                                                                                                                                                                                                                                |
| POST/DELETE       | POST `/listings/:id/report` (favorites: see below)                                             | user — 30 per minute                                                                                                                                                                                                                                                                                                                      |
| GET               | `/listing_categories/:id/attributes` | public — a category's listing form: its attribute definitions, deals and price units. Real estate (عقارات وأراضي) contract: `docs/real-estate-api.md` |
| GET/POST          | `/wanted_requests[/:id]`, GET `/wanted_requests/:id/contact`, GET `/me/wanted_requests`, POST `/me/wanted_requests/:id/close` | public list; user to create, contact (عندي اللي بيدوّر عليه) and close; reviewed like listings |
| GET/POST/PATCH/DELETE | `/me/saved_searches[/:id]`, POST `/me/saved_searches/:id/open` | user — نبهني: saved real estate filters, at most 10, pushed when a match is approved (one push an hour) |
| PATCH/GET         | `/admin/listings/:id/inspection`, `/admin/wanted_requests[/:id]`, `…/approve`, `…/reject` | admin, super_admin |
| GET/PATCH/DELETE  | `/admin/listings[/:id]`, `/admin/listings/:id/approve`, `/admin/listings/:id/reject`                                   | admin, super_admin                                                                                                                                                                                                                                                                                                                        |
| GET               | `/admin/users?role=`                                                                                                   | super_admin                                                                                                                                                                                                                                                                                                                               |
| PATCH             | `/admin/users/:id` (`role`, `verified`)                                                                                | super_admin                                                                                                                                                                                                                                                                                                                               |
| GET               | `/app_config`                                                                                                          | none — `{ data: { features, support: { instapay, instapay_link, vodafone_cash, message }, contact: { facebook_url, whatsapp }, android: { min_version_code }, dorfsys_api_url } }`; `features` per caller (switch, audience (everyone, phones, percent) and version/platform limits at `/admin/feature_flags`), the rest at `/admin/app_settings`; unset = `null`, cached 5 min privately (`Vary: Authorization, …`)                                                                       |
| GET               | `/notifications?unread=true`                                                                                           | user, or guest token + `X-Installation-Id` (that install's campaigns)                                                                                                                                                                                                                                                                     |
| PATCH             | `/notifications/:id/read`, `/notifications/read_all`                                                                   | user, or guest token + `X-Installation-Id`                                                                                                                                                                                                                                                                                                |
| PUT               | `/devices/:installation_id` (`token`, `locale`, `app_version`, `platform`)                                             | public or user — registers the install for push; `platform` is `android` or `ios` (the PWA); see `docs/push-notifications.md`                                                                                                                                                                                                             |
| POST              | `/devices/:installation_id/detach`                                                                                     | user (own device) — call on logout                                                                                                                                                                                                                                                                                                        |
| GET               | `/topics` (header `X-Installation-Id`)                                                                                 | public — topics the app can opt into, with `subscribed`                                                                                                                                                                                                                                                                                   |
| PUT/DELETE        | `/devices/:installation_id/topics/:key`                                                                                | public or user — opt in / out                                                                                                                                                                                                                                                                                                             |
| GET               | `/up`                                                                                                                  | health check (outside `/api/v1`)                                                                                                                                                                                                                                                                                                          |

Lists accept `page` and `per_page` (default 12, max 100) and return
`{ data: [...], meta: { page, per_page, total, total_pages } }`.
Errors always look like `{ "error": { "code", "message", "details" } }`; `message` is Arabic and
`code` is stable, so clients branch on `code`.

### Example

```bash
curl -X POST localhost:3000/api/v1/auth/login \
  -H 'Content-Type: application/json' \
  -d '{"phone":"01000000000","password":"change-me-please"}'

curl localhost:3000/api/v1/me -H "Authorization: Bearer <token>"
```

## Account deletion

Required by Google Play. A user deletes their account in the app (`DELETE /api/v1/me` with their
password) or without the app on the public page `/account/delete` (phone + password, rate-limited;
this is the URL in the Play Data safety form). Super admins cannot delete themselves.

`Users::DeleteAccount` keeps the `users` row as an anonymised tombstone (articles and reviews still
point at it), and removes everything personal: firms, notifications, the profile picture, authenticator and recovery codes, and the name, phone, email
and password. The user's devices become guest installs.

## Admin dashboard

Open `http://localhost:3000/admin/login` and sign in with the seeded super admin. The bare domain
redirects to `/admin`.

- Built in-house: server-rendered ERB, Tailwind (`app/assets/tailwind/application.css`), inline SVG
  icons and three small scripts (`app/assets/javascripts/`). No admin gem, no JavaScript framework, nothing to license.
- Arabic, right-to-left; light and dark themes (follows the system until you pick one). Works on
  phone screens and installs as a PWA (manifest and service worker scoped to `/admin`).
- `super_admin` and `admin` users can sign in. An admin can read every page (`index` / `show`,
  `READ_ACTIONS` in `Admin::BaseController`) but changes nothing except approving and rejecting
  firms and articles (`allow_reviewers`) and editing or deleting their own firms and articles
  (`allow_owners`, the API's owner rule); write controls are hidden from them and any other action
  redirects to the dashboard. PgHero and the jobs dashboard stay super-admin only. The session lasts a week (the cookie survives a
  browser restart), login is rate-limited, and access is re-checked on every request (a demoted
  admin loses access at once).
- **Two-factor sign-in** for reviewers, set by `REVIEWER_MFA_MODE` (`off` / `optional` / `required`):
  an authenticator-app code after the password, with recovery codes. Production uses `required`.
  Anything but `off` needs the
  Active Record Encryption keys (see `.env.example`). Design: [`docs/reviewer-totp-design.md`](docs/reviewer-totp-design.md).
- **Soft delete:** deleting a user, firm or article hides it and can be undone (restore); a separate
  action deletes it for good.
- **Web push:** a super admin can turn on notifications in their browser, which then gets the same
  pushes as their inbox (new submissions, for one). Needs the five `FIREBASE_*` web variables.
- **Search** across the dashboard from the top bar.
- Super admins also get PgHero at `/admin/pghero` (slow queries; needs `pg_stat_statements`, enabled
  in `docker-compose.yml`) and the job dashboard at `/admin/jobs`.
- Brand images: originals in `public/brand/` (logo, cover, splash, village photo). The dashboard uses
  web-optimized copies in `public/brand/web/`. Regenerate them with ImageMagick if the originals
  change (see the commit that added them).

| Page              | What you can do                                                                                                                      |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------ |
| لوحة التحكم       | Counters, firms and articles waiting for review, recent activity                                                                     |
| طلبات المراجعة    | Every firm and article waiting for review, in one queue                                                                              |
| الأنشطة           | Filter / search, add, edit, approve, reject with a reason, suspend, restore, delete; shows whether the firm is visible to the public |
| الأخبار والمقالات | Draft, publish now or schedule; filter by kind and review status; approve or reject users' submissions                               |
| التصنيفات         | Add, edit, order, enable/disable, upload / remove the icon image (can't delete a category that has firms)                            |
| المستخدمون        | Search, change role, reset password, add a firm for the user, see firms and devices, restore                                         |
| الأجهزة           | Installs registered for push: user, app version, last seen                                                                           |
| الإشعارات         | Send an in-app notification + push to one user                                                                                       |
| حملات الإشعارات   | Send or schedule a push to a topic (everyone, news, …); cancel a scheduled one                                                       |
| المواضيع          | Push topics: public ones are listed in the apps for opt-in; manage members                                                           |
| الميزات           | Feature flag switches read by the apps through `GET /api/v1/app_config`; who gets a flag (everyone, or a list of phones) is set on the same page |
| إعدادات التطبيق   | Support accounts (InstaPay, Vodafone Cash), thank-you message, Facebook / WhatsApp, minimum Android version |

Approve / reject use the same services as the API, so role promotion and notifications behave the
same everywhere.

## Support and contact (no subscriptions)

The platform is free. There are no plans or subscriptions (removed 2026-12-15); supporting it is
optional. A super admin sets, at `/admin/app_settings`:

- the InstaPay address (and an optional `ipn.eg` payment link) and the Vodafone Cash number shown
  on the apps' support screen, with a thank-you message (a default one is sent while it is unset);
- the Facebook page and WhatsApp number of the apps' "contact us";
- the minimum Android `versionCode`: older installs are forced to update from Google Play.

All of it reaches the apps through `GET /api/v1/app_config` within 5 minutes. The migration that
created the settings copied `INSTAPAY_ADDRESS` / `VODAFONE_CASH_NUMBER` from ENV, which nothing reads
any more.

### Daily jobs

Marketplace listings expire 30 days after approval or renewal. A daily job turns them `expired` and
pushes the owner a reminder 3 days before and a notice on expiry, once per expiry cycle
(idempotent):

```bash
bin/rails marketplace:expire_listings
# In production the listing-expiry CronJob calls GET /internal/cron/listing_expiry at 03:00 Cairo.
```

The listing duration, the per-user limits (5 pending or active, 10 new a day), the report threshold,
the blocked words and the طلبات الشراء والإيجار and نبهني limits are set by super admins at `/admin/market_settings`
(`MarketSettings`, no deploy). A field left empty takes `config/marketplace.yml`'s value, which the
ENV variable named there overrides (`MARKETPLACE_LISTING_DAYS`, `MARKETPLACE_MAX_OPEN_LISTINGS`, …).

## Deploy

Production runs on a single-node k3s cluster. **Publishing a GitHub Release deploys it** (merging
to `main` does not): `.github/workflows/deploy.yml` runs on a self-hosted runner on the node, checks
out the release tag (which must be on `main`), builds the image and commits the release to the
`production` branch; Argo CD applies that branch. Only the latest release deploys, never a
pre-release or an older one.

- Cluster, secrets and backups: [`deploy/k8s/README.md`](deploy/k8s/README.md)
- Argo CD: [`deploy/argocd/README.md`](deploy/argocd/README.md)
- The runner: [`deploy/runner/README.md`](deploy/runner/README.md)
- Monitoring (dashboards, alerts, metrics; the shared stack is github.com/dorfsys/observability): [`deploy/k8s/observability/README.md`](deploy/k8s/observability/README.md)

By hand:

```bash
bin/deploy                    # build HEAD's image on the server, publish it, wait for Argo CD
bin/deploy status             # pods, Argo CD apps, running image, images kept on the node
bin/deploy rollback <sha>     # publish an image already on the server
```

| Piece              | How it works                                                                                                                                                                                                                                                                                 |
| ------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| App                | `Dockerfile` (Ruby 4.0.10, Puma on `PORT`=3000, non-root)                                                                                                                                                                                                                                    |
| Migrations / seeds | The `db-migrate` Job (an Argo CD Sync hook, `deploy/k8s/migrate.yaml`) runs `db:prepare_locked` once per deploy, before the web pod rolls out: migrates, and seeds an empty database. Web pods never migrate (`DB_PREPARE_ON_BOOT=0`), so migrations must work with the code already running |
| Files              | `database` Active Storage service: files are kept in PostgreSQL (`stored_files`), served by signed URLs                                                                                                                                                                                      |
| Marketplace expiry | A k8s `CronJob` calls `GET /internal/cron/listing_expiry`, protected by `CRON_SECRET`                                                                                                                                                                                                        |
| Background jobs    | Solid Queue inside Puma (`SOLID_QUEUE_IN_PUMA=1`): push notifications and scheduled campaigns                                                                                                                                                                                                |
| Backups            | `db-backup` `CronJob` twice a day: encrypted `pg_dump` to Cloudflare R2, reported to Slack                                                                                                                                                                                                   |

Run the production image locally:

```bash
docker build -t village-platform .
docker run --rm -p 3000:3000 -e DATABASE_URL=postgres://postgres:postgres@host.docker.internal/aghour_services_production \
  -e SECRET_KEY_BASE=$(bin/rails secret) -e SUPER_ADMIN_PASSWORD=change-me village-platform
```

## Next steps (planned)

1. Move files from PostgreSQL to S3 / R2 before they grow.
2. Move FCM topic membership to the topicSubscriptions API before the Instance ID API shuts down (2027-09-29).
3. Run Solid Queue in its own Deployment before campaigns compete with web requests.
