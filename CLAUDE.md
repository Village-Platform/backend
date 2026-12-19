# CLAUDE.md

@RTK.md
@MENTOR.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

JSON API backend (Rails 8.1, Ruby 4.0.1, PostgreSQL) for a village services app in Aghour Al Kubra,
Egypt. A native Android app is the main client. Arabic is the default locale throughout.
See `README.md` for the full endpoint table, role matrix and deploy steps; `docs/push-notifications.md`
for the push contract with the Android app.

## Commands

```bash
docker compose up -d db                  # PostgreSQL on host port 5434 (set DB_PORT=5434 in .env)
bin/setup --skip-server                  # bundle install, copy .env, db:prepare (without --skip-server it boots the server)
bin/rails db:reset                       # drop/recreate/seed development (seeds.rb + demo.rb)
bin/rails s
bin/rails tailwindcss:watch              # rebuild admin CSS on change; run beside the server

bundle exec rspec                        # full suite
bundle exec rspec spec/requests/api/v1/firms_spec.rb        # one file
bundle exec rspec spec/requests/api/v1/firms_spec.rb:25     # one example by line

bin/rubocop                              # rubocop-rails-omakase; -a to autocorrect
bundle exec brakeman -q --no-pager       # security scan

```

`bin/rubocop` currently reports 2 pre-existing offenses in `config/application.rb` — don't treat a
clean run as the baseline. `.env.example` has no `DB_PORT` line even though `config/database.yml`
reads one; add it by hand when the DB is on 5434. Run `bundle exec rspec` before you start editing
so you know which failures are yours (see **Testing**).

## Architecture

### Two front doors, one domain

The app is **not** `api_only`. Both halves share the models, policies and services:

- **`/api/v1/*`** — `ApplicationController < ActionController::API`. Stateless, JWT bearer tokens
  (`JsonWebToken`, 30-day, HS256 off `secret_key_base`), authorized with Pundit. New endpoints
  subclass `Api::V1::BaseController` (an empty subclass that exists as the API-only seam); the
  super-admin endpoints live under `Api::V1::Admin::`.
- **`/admin/*`** — `Admin::BaseController < ActionController::Base`. Cookie session
  (`AdminSession`, 1-week TTL from sign-in, persistent cookie, re-checks the reviewer role on every request), server-rendered ERB,
  Arabic RTL, Tailwind (`app/assets/tailwind/application.css` → `app/assets/builds/tailwind.css`)
  and inline SVG icons (`Admin::IconsHelper`). Deliberately no admin gem and no JS framework —
  keep it that way. `Admin::SessionsController` sits outside `BaseController` (it can't require an
  admin) and carries Rails 8 `rate_limit` plus `reset_session` against fixation.

### Admin design system

Colour has exactly one definition site: eleven rgb channel triplets (`--gold`, `--surface`, …) in
`application.css`, mapped once into `@theme` as `--color-*`. The themes redefine those channels
under `[data-theme]`, so **every utility flips automatically and there are no `dark:` variants
anywhere** — add one and you have created a second definition site. The two logo colours each
mean one thing: green (`primary`/`brand`) is action and selection, gold (`gold`/`goldink`/`highlight`)
is "waiting for you" (pending counts, the current month); red is errors only. Buttons are plain
`.btn`, never gold. Repeated patterns are
`@apply` components in `@layer components` (`.card`, `.btn`, `.tbl`, `.badge-*`, `.stat`, `.tab`,
`.switch`); keep them there rather than repeating utility strings across views.

Three theme states: no `admin_theme` cookie follows `prefers-color-scheme`, `light`/`dark` pin it.
The dark block is declared twice — once guarded by `:root:not([data-theme="light"])` inside the
media query, once as `:root[data-theme="dark"]` — and dropping that guard makes an explicit light
choice lose to a dark OS. `Admin::ThemeController` writes the cookie against an allowlist because
the value lands in an HTML attribute. Two rules cannot be utilities and stay hand-written: the
`body.nav-open .sidebar` drawer and `.brand-mark` visibility, both keyed off an ancestor.

Brand images come in pairs (`mark.png`/`mark-light.png`, `logo.png`/`logo-light.png`); render them
through `brand_mark` / `brand_logo`, which ship both and let CSS pick, since an `<img>` cannot swap
source by media query.

Admin view copy says **نشاط** and **تصنيف**, not منشأة/قسم. `config/locales/*.yml` deliberately
still says منشأة: those strings reach the Android client, where a rename is a contract change.

Admin approve / reject actions call the same `Firms::Review` / `Articles::Review` services as the
API, so role promotion and notifications can't drift apart.

### API request pipeline

`ApplicationController` mixes in `Pundit::Authorization` and three concerns, and every API controller
relies on all of them:

- `Authentication` — `current_user` from the `Authorization: Bearer` header; `authenticate_user!`.
- `ErrorHandling` — `rescue_from` for the whole app. **Prefer bang methods** (`create!`, `update!`,
  `find`) and let exceptions become responses rather than hand-writing error branches.
  `Submissions::ReviewError` and `Pundit::NotAuthorizedError` are mapped here too.
- `Pagination` — `paginate(scope)` returns `[records, meta]`; `per_page` clamps to 50.
  `Admin::BaseController` includes it as well, so dashboard index pages paginate the same way.

Two response envelopes, used everywhere:

```jsonc
{ "data": …, "meta": { "page", "per_page", "total", "total_pages" } }
{ "error": { "code": "not_found", "message": "<localized>", "details": {…} } }
```

Render through `render_record` / `render_collection` / `render_error`. The `code` is an i18n key
under `errors.api.*` — adding an error code means adding it to `config/locales/ar.yml`, the only API
locale file (`available_locales` is `[:ar]`; `en.yml` was removed).

### Layers

- **Serializers** (`app/serializers/`) are plain classes with a `self.render(record)` class method —
  not ActiveModel::Serializers, not jbuilder. They assume associations are preloaded; when you add a
  field backed by an association, add the `includes` in the controller too.
- **Policies** (`app/policies/`) use Pundit. Controllers call `policy_scope`, `authorize` and
  `permitted_attributes(Model)` — strong params for the API live in the *policy*, not the controller,
  so permissions can vary by role (see `FirmPolicy#permitted_attributes` adding `:status` for super
  admins). Admin controllers use ordinary `params.require(...).permit(...)` instead.
- **Services** (`app/services/`) hold multi-step domain operations with a `self.call(**kwargs)` entry
  point. They own the transactions and the row locks.
- **Admin views** build on `Admin::UiHelper` (`page_header`, `nav_link`, `badge` / `enum_badge`,
  `egp`, `fmt_time`, `filter_params`) and `Admin::IconsHelper#icon`. Reach for those before writing
  new markup, and for `like(term)` / `destroy_and_redirect` in `Admin::BaseController` when adding a
  search box or a delete action. Row actions on index tables go in one ⋯ menu
  (`Admin::ActionsHelper#row_actions` with `row_link` / `row_button`), never loose buttons; bulk
  actions use `bulk_bar` / `bulk_button` / `bulk_check` and controller actions built on
  `Admin::BulkActions#bulk_apply` (each record through its single-row code path; bulk delete skips
  soft-deleted rows, since destroying one again deletes it for good). Confirm a form with `data: { confirm: "…" }`: one `<dialog>` in
  the admin layout serves them all (optional `confirm_detail`, `confirm_label`, `confirm_tone`);
  never call `window.confirm`. Show pages are `record_tabs` (`Admin::TabsHelper`): a details tab, then
  one tab per association: `t.record :owner, "المالك", @firm.owner` for a belongs_to (a summary card from
  `record_summary`), `t.tab` for lists loaded with `tab_pagy(scope, :key)` and paged with `tab_pagination`;
  shared list partials live in `admin/shared/tabs/`. Every `<select>` becomes a searchable combobox
  (`admin_select.js`, at most 20 suggestions, Arabic spellings folded like `ArabicText`; a `multiple`
  select picks into chips); `data: { plain: true }` opts one out. A user's firms move in bulk: check
  rows, pick one owner, `PATCH /admin/users/:id/firms/transfer`; attaching takes `firm_ids[]`.
  **Every table of records is selectable, with its model's one bulk bar**: `model_bulk_bar(:firms, form_id)`
  (`Admin::BulkBarsHelper`) on the index page, in show-page tabs, the review queue and the dashboard
  alike, plus `bulk_check_all` / `bulk_check` in the table. A model's bulk actions mirror its row actions
  and are defined only in that helper; a new table of an existing model reuses the bar, a new model adds
  a `when` there and `bulk_*` actions in its controller. Models whose rows have no action (comments,
  reactions, favorites, reports, subscriptions) get the selection and count only.

## Domain rules that span files

These are easy to break from a single file and are covered by request specs:

- **Every API call carries a token**, the user's or a guest's (`POST /api/v1/auth/guest`).
  `Api::V1::BaseController` runs `require_api_token!`, enforced only with `API_TOKEN_REQUIRED=1`
  so old app versions keep working; `/auth/*`, `app_config` and `categories#icon` skip it. Guest
  tokens carry `typ: "guest"` and no `sub`, and `user_from_token` refuses any typed token — keep
  that check, or a guest token reaches `User.find_by(id:)`. New endpoints get the guard for free;
  skip it only for something a client must reach before it holds a token.
- **Firm visibility** is `Firm.visible`, currently just `active`. Any new public listing must go
  through `Firm.visible` or `policy_scope(Firm)`, so the rule stays in one place.
- **There are no subscriptions or plans** (dropped 2026-12-15, `DropSubscriptions`). Support is
  optional: the InstaPay / Vodafone Cash accounts, the thank-you message, the contact links
  (Facebook, WhatsApp) and the minimum Android `versionCode` are `AppSetting` rows edited by super
  admins at `/admin/app_settings` and served by `GET /api/v1/app_config` (`AppSetting.app_config`,
  unset = `null`). Only keys in `AppSetting::DEFINITIONS` exist; phones are stored via `PhoneNumber`.
  Notification kinds 0-3 were the subscription kinds: never reuse those integers.
- **An approved firm or article stays approved when edited.** `Firms::Update` / `Articles::Update`
  only change the status when an author edits a *rejected* record: that resubmits it (`pending`,
  reason cleared, reviewers notified). Every other edit, by anyone, keeps the status. Firm JSON carries `can: { update, destroy, moderate }` from `FirmPolicy`
  for the current user, which the apps use to show controls — the policy still decides.
- **The author decides where a firm or article starts.** `FirmPolicy#create?` / `ArticlePolicy#create?`
  allow any signed-in user; `Firms::Create` / `Articles::Create` then ask
  `User#can_publish_directly?` (reviewers only). Direct publishers go live; everyone else, firm
  admins included, submits `pending`. `User#pending_cap` caps normal users at
  `User::MAX_PENDING_SUBMISSIONS` waiting (`403 too_many_pending`); firm admins have no cap.
  A firm's approval (`Firms::Review#approve`) notifies its owner (inbox + push) and promotes them to
  firm admin,
  and `Submissions::NotifyReviewers` tells the super admins only (admins review from the
  dashboard counters). Both creates lock the author row, since the cap counts rows. The client never sends a status for this.
- **Roles: `admin` (3) sits beside `super_admin` as a reviewer** (`User#reviewer?`,
  `User.reviewers`). It publishes directly, its firms count as visible like a super
  admin's, and it reviews. On the dashboard it reads every `index` / `show` page (`READ_ACTIONS`) but
  writes only through actions opened with `allow_reviewers` (approve / reject) and, on its own firms
  and articles, `allow_owners` (edit / update / destroy, checked with the API's Pundit policy; owner,
  status, featured and push topic stay super-admin only). Views hide write controls behind
  `current_admin.super_admin?`, or `can_change?(record)` for owner actions.
  It cannot lift a moderation suspension (`Firms::Review`). Old app versions receive `role: "admin"`
  from `/me`.
- **Review state.** Firms reuse `pending`; a rejected firm is `suspended` **with** `rejection_reason`
  (`Firm#rejected?`), so old apps never meet a new status string. Articles have `review_status`
  (pending/approved/rejected, default approved) beside `published_at`, and `Article.published` /
  `#published?` require approved, as do `Notifications::Destination` and `SyncPushCampaign`, so no
  push goes out for an unreviewed article. Approval makes a firm public at once. Approve / reject go through `Firms::Review` /
  `Articles::Review` from both the API and the dashboard.
- **Races on unique indexes** are caught by `rescue_from ActiveRecord::RecordNotUnique` (`409 duplicate`).
- **Feature flags fail closed, and are worked out per caller.** `GET /api/v1/app_config` returns
  `FeatureFlags.resolve(feature_context)`, all from the `feature_flags` table edited at
  `/admin/feature_flags` (no deploy). A flag is on for a caller when its switch (`enabled`, the master
  switch) is on AND the caller is in its audience: `for_everyone` (guests included), or a signed-in user
  whose phone is in `allowed_phones` (one number per line, normalized on save with `PhoneNumber`, compared
  with the user's phone normalized the same way), or a sticky `percent` of signed-in users (crc32 of
  `key:user_id`; `FeatureFlag#on_for?`). `min_app_version` and `platforms` are limits on everyone, for
  compatibility, never to keep someone out. A flag with no audience is on for nobody, even when switched
  on. User and percent come from the token; version and platform from client headers (`X-App-Version`,
  `X-Platform`, else the `devices` row for `X-Installation-Id`) and fail closed when unknown. Because the
  answer depends on the caller, `app_config` is cached `private` with `Vary`; keep it so. An endpoint a feature needs
  checks `FeatureFlags.enabled?` itself (as `DorfsysTokensController` does), since hiding a screen keeps no
  one out. `key` is a contract with the Android app — `attr_readonly`, never renamed; add new keys to
  `DEFAULTS`.
- **`Notifier.notify` is idempotent** via `dedupe_key`. The daily marketplace job relies on this —
  running it twice must send nothing new.
- **Push: the inbox is the source of truth, FCM only delivers.** `Notifier.notify` writes the
  `notifications` row and enqueues one `PushNotificationJob` per device *in the same transaction*
  (Solid Queue is in the primary DB, so that is a transactional outbox). Every push carries a
  destination (`Notifications::Destination`: `screen` from a closed list + `id`); the app opens the
  inbox for a screen it does not know, so add screens server-side first. Groups and everyone are
  `NotificationCampaign`s to topics (`DeliverCampaignJob`: one topic send + inbox rows, idempotent,
  at-least-once). Contract with the app: `docs/push-notifications.md`.
- **Guests have an inbox per install: fan-out on write.** A notification belongs to exactly one of
  `user_id` / `device_id` (check constraint). `DeliverCampaignJob` writes a row per guest device
  (`Topic.recipient_guest_device_ids`; signed-in devices get their user's row instead), and nothing
  else ever writes a device row: personal notifications must never reach a guest inbox, because
  `X-Installation-Id` is not a secret and is all a guest presents. Sign-in hides the device's rows,
  logout shows them again; nothing is moved. `notifications.device_id` cascades on delete because
  `Devices::Register` hard-deletes stale installs. Cost grows as campaigns × installs: prune old
  installs (`last_seen_at`) before it matters, or derive the guest inbox on read.
- **Topic membership lives in our DB, FCM holds a mirror.** `topics` / `topic_subscriptions` (user or
  guest device) are the truth; `SyncDeviceTopicsJob` reconciles a device with FCM. FCM cannot list
  members, so never "read back" from it. `Topic.key` is the FCM topic name — `attr_readonly`.
  `Topic.everyone` (`all`) is implicit membership for every device and creates itself if missing.
- **Devices belong to an install, not a token.** `devices.installation_id` is stable, `token`
  rotates. An anonymous request can never modify a device that has a user (`Devices::OwnershipError`
  → 403); logout calls `detach`, which also pulls the token out of that user's topics.
- **Food ordering: the Android app talks to DorfSys directly** (`docs/food-ordering.md`); our backend
  never relays a menu, cart or order. It only signs a 15-minute ES256 token for signed-in users
  (`POST /api/v1/dorfsys/token`, `DorfsysToken`), which DorfSys verifies with our public key, and sends
  `dorfsys_api_url` in `app_config`. The token carries the user's id, name and phone: never add more
  without changing the contract with DorfSys. The tab is behind the `food_ordering` flag (tester phones in its list at `/admin/feature_flags`), and the token endpoint refuses users outside it (`403 feature_unavailable`). DorfSys posts each status change of an order back to `POST /api/v1/dorfsys/events` (no API token: `DorfsysWebhook` checks the HMAC signature with `DORFSYS_WEBHOOK_SECRET`), and `FoodOrders::StatusEvent` turns it into a `food_order_status` notification deduped by the event id; `preparing`/`ready` use `Notifier.notify(push: false)`.
- **All Google calls go through `Fcm.client`** (`Fcm::Client`, a thin layer over the `fcm` gem that
  turns its status hashes into `Fcm::*` errors): `send_to_token(s)`, `send_to_topic(s)`,
  `send_to_condition`, and topic membership through the gem's `batch_topic_subscription`.
  **Deadline:** that is the legacy Instance ID API, removed by Google on 2027-09-29; move
  `subscribe`/`unsubscribe` to the topicSubscriptions REST API before then. Specs get `FakeFcm`
  automatically (`spec/support/fake_fcm.rb`); nothing in the suite reaches the network. No
  `FCM_SERVICE_ACCOUNT_JSON` = logged no-op.
- **Instant Slack messages go through `SlackActivity`**: `#activity` (`SLACK_ACTIVITY_WEBHOOK_URL`) for
  sign-ups, completed sign-ins, submissions, review decisions, campaigns, the
  marketplace run and account deletions; every one of those is also posted to `#dorfsys-activities`
  (`SLACK_DORFSYS_ACTIVITIES_WEBHOOK_URL`, `SlackActivity::ACTIVITY_CHANNELS`). `#alerts`
  (`SLACK_ALERTS_WEBHOOK_URL`) gets security events only.
  A channel without its URL is off. Call the message method after the save; `say` never raises and
  `SlackActivityJob` does the HTTP, so Slack can never break a request. Bursty events use `say_once`.
  Messages carry name, role and at most the phone's last four digits, and escape `<>&` so user text
  cannot ping a channel. Deploys post to `#alerts` from the workflow (`SLACK_DEPLOY_WEBHOOK_URL` secret).
- **Payment screenshots are never public.** Controllers authorize first, then redirect to a URL that
  expires in 5 minutes (`ScreenshotRedirect`). Max 4MB, PNG/JPEG/WEBP.
- **Payment account numbers live in ENV** (`INSTAPAY_ADDRESS`, `VODAFONE_CASH_NUMBER`), surfaced by
  `PaymentMethods.all` — never hardcode them.
- **Phones are normalized** (`normalizes :phone`, digits and `+` only), so a lookup by raw input has
  to go through `User.normalize_value_for(:phone, input)` — seeds and the admin login already do.
  Firm phones go further (`PhoneNumber`): Egyptian numbers in any spelling (+2010…, 0020…, 2010…,
  010…) are stored in the local form `010…`; older rows are rewritten by `Firms::NormalizePhones`, from
  `/admin/firm_phones` (super admins) or `bin/rails firms:normalize_phones`. The same page (and
  `bin/rails firms:duplicate_phones`) lists live firms sharing a number (`Firms::DuplicatePhones`),
  which must be fixed by hand before the unique index on `firms.phone`.
- **Nearly every association is `dependent: :restrict_with_error`.** Deletes fail loudly instead of
  cascading; surface the message (`destroy_and_redirect` in admin, `errors.api.cannot_delete` in the
  API) rather than working around the restriction.

## Storage

`lib/active_storage/service/database_service.rb` is a custom Active Storage service that keeps file
bodies in PostgreSQL (`stored_files`), served by `StoredFilesController` through signed expiring
URLs. It exists because the app was first hosted without a persistent disk. Development uses `:local`, test uses `:test`,
production defaults to `database` (override with `ACTIVE_STORAGE_SERVICE`). Switch to S3/R2 before
files get large or numerous.

## Uploaded images (avatars, firm and article attachments)

`User has_one_attached :avatar` (≤ 2MB) and `ImageAttachments` (`has_many_attached :attachments`, at
most 5, ≤ 4MB each) on `Firm` and `Article`. PNG/JPEG/WEBP via `ImageValidation`; the API's upload
actions set the content type from the bytes (`ImageUploadParam`), because Active Storage otherwise
falls back to the client's claim for bytes it cannot identify. URLs (`AttachmentSerializer`) are
relative paths to Active Storage's **proxy** route: no token needed (image loaders send none),
unguessable (signed blob id), cached forever (a new file gets a new URL). They are capability
URLs: anyone holding one can fetch the image until it is removed. A new image goes through
`Firms::Update` / `Articles::Update` (`image:`) so it triggers re-review like any edit; removal does
not. A soft delete removes the images too (Active Storage's attachments association always has
`dependent: :destroy`, and acts_as_paranoid runs the destroy callbacks). Preload with
`attachments_attachments: :blob` wherever firms or articles are listed.

## Category icons

`Category has_one_attached :icon_image` (PNG/JPEG/WEBP, ≤ 512KB). The apps read `icon_url`
(categories and the `category` inside firms): a **relative** path to the public
`GET /api/v1/categories/:id/icon?v=<icon_version>`, which streams the image with a one-year
`immutable` cache when `v` matches the content (an hour otherwise) — unlike payment screenshots,
these are public. The `icon` string column stays for older Android versions and to pick the default
image. Preload with `with_attached_icon_image` / `includes(category: { icon_image_attachment: :blob })`.

## Seeds

- `db/seeds.rb` is the base data every environment needs and must stay idempotent: the super admin
  (from `SUPER_ADMIN_PHONE` / `SUPER_ADMIN_PASSWORD`), the 12 categories and a welcome article. Each category gets its default image (`Category#attach_default_icon!`,
  `db/seeds/category_icons/<icon>.png`) only if it has none; production backfills existing rows with
  `bin/rails categories:attach_default_icons`.
- `db/seeds/demo.rb` is loaded only in development or with `SEED_DEMO=1`. It imports the real
  Aghour Al Kubra places from `db/seeds/aghour_al_kubra_places.json`, mapping the source's detailed
  Arabic types onto the category names from `seeds.rb` with `fetch` — so renaming a category in
  `seeds.rb` breaks the import loudly. Every place is owned by the super admin.
- Re-running must create nothing new: match on natural keys with `find_or_initialize_by` and only
  set `owner` / `status` when `new_record?`.

## i18n

Arabic (`:ar`) is the default, English is the fallback; API clients pick with `Accept-Language`.
`ApplicationController#switch_locale` reads the first two characters of that header;
`Admin::BaseController` forces `:ar` regardless.

- API-facing strings go through `config/locales/ar.yml`.
- Admin page copy, `notice:` and `alert:` are **hardcoded Arabic** in the views and controllers;
  that's the convention there, don't start extracting it.
- The exceptions already extracted are `config/locales/admin.{ar,en}.yml` (login page, bulk-action
  flashes) and the `enums.*` / `activerecord.*` trees in `ar.yml`, which `Admin::UiHelper#enum_label`
  and `enum_options` read for labels and `<select>` options. Those trees are Arabic-only on purpose.

## Testing

RSpec + FactoryBot, overwhelmingly **request specs** (`spec/requests/`) that exercise real HTTP in
and JSON out — there are no model unit specs, so put new coverage at the request level. Only the
reminders job and the custom storage service have their own specs (`spec/jobs/`, `spec/services/`).

- Helpers: `json` (parsed body), `auth_headers(user)` (API), `sign_in_admin` (dashboard).
- Factory traits carry the domain setup: `create(:user, :firm_admin)`, `create(:firm, :pending)`.
- `ActiveSupport::Testing::TimeHelpers` is included for `travel_to`.
- **The app's time zone is Cairo and Egypt observes DST.** A day count computed as
  `((ends_at - now) / 1.day).ceil` across the October fallback is off by one, so any spec asserting a
  day count needs `travel_to` on a fixed date.
- `spec/seeds_spec.rb` runs the real seeds with `SEED_DEMO=1` and asserts both their content and
  their idempotence, so it has to be updated in the same change as `db/seeds/demo.rb`.
- `spec/requests/admin/brand_assets_spec.rb` fails if a view references a `/brand/web/*` image that
  isn't in `public/`.

As of 2026-12-15 the full suite passes.

## Style

`rubocop-rails-omakase`: double quotes, and **spaces inside array/hash literal brackets**
(`[ :en ]`, `%i[ mri windows ]`). Policies use endless method definitions (`def index? = true`).
Models lean on Rails 8 features already in use here: `enum ... validate: true`, `normalizes`,
and range-based scopes (`where(starts_at: ..Time.current)`).

## Deployment

Production runs on a single-node k3s cluster (`deploy/k8s/`), built from
`Dockerfile` and rolled out with `bin/deploy`. Publishing a GitHub Release (tag on `main`; only the
latest release) runs it on the node through a self-hosted GitHub Actions runner — a merge to `main`
does not deploy (`.github/workflows/deploy.yml`, `deploy/runner/README.md`); the
node takes no inbound connections. The repo is public, so never give that workflow a `pull_request`
trigger or run CI on that runner. `bin/deploy` builds the image and commits `deploy/k8s` (with the
tag) to the `production` branch; **Argo CD** (`deploy/argocd/`) applies
that branch with self-heal, so `kubectl apply`/`edit` on those resources gets reverted, and the
`newTag` on main is not what is live. Monitoring (collector, Prometheus, Loki, Tempo, Grafana) is
a shared stack in another repo, github.com/dorfsys/observability; this repo ships only its own part,
`deploy/k8s/observability/` (dashboards, alert rules, postgres-exporter), which Grafana finds by label.

- Background jobs: **Solid Queue**, tables in the primary database, run inside Puma when
  `SOLID_QUEUE_IN_PUMA=1` (set in `deploy/k8s/config.yaml` and `.env.example`; otherwise run
  `bin/jobs`). Production and development use it; test uses `:test`. Move it to its own Deployment
  before campaigns compete with web requests — and watch memory: the plugin forks extra Ruby
  processes on a 2 GB node.
- Database backups: the `db-backup` `CronJob` (`deploy/k8s/backup.yaml`) dumps every 12 hours, reports each run to Slack #activity, and uploads
  through an rclone `crypt` remote to Cloudflare R2. Setup and restore are in `deploy/k8s/README.md`.
  `BACKUP_PASSPHRASE` is the only key to the backups.
- The marketplace expiry: a k8s `CronJob` curls `GET /internal/cron/listing_expiry` with
  `CRON_SECRET`, compared with `secure_compare` (`Internal::CronController`).

## Deployment constraints

- Payment screenshots cap at 4MB, a leftover of Vercel's 4.5MB request-body limit. Clients may rely
  on it, so treat raising it as an API change (and check the ingress body-size limit).
- **Migrations run only in the `db-migrate` Job** (`deploy/k8s/migrate.yaml`), an Argo CD Sync hook
  between Postgres (sync wave 0) and `web` (wave 2); web sets `DB_PREPARE_ON_BOOT=0`, so
  `bin/docker-entrypoint` skips `db:prepare_locked` there (it still runs it by default, e.g. in
  `docker run`). A failed migration stops the sync before web rolls out. The old pod serves during the
  migration, so **migrations must be compatible with the running code** (expand, then contract in a
  later release). `db:prepare_locked` keeps its advisory lock against concurrent schema loads.
- `ruby-vips` is in the `:production` group only (libvips is installed in the `Dockerfile`), so
  image variants can't be exercised locally without installing it.
