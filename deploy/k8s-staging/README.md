# Staging

`deploy/k8s` in its own namespace (`village-staging`): its own Postgres (5 Gi volume), secret and host,
`aghour-staging.dorfsys.com`, on the same node as production. About 0.3 CPU and 1 GB of memory at rest.
Nothing is shared with production except the node, so a bad migration here cannot touch production data.

Differences from production (`kustomization.yaml` and its patches): no `db-backup`, demo data
(`SEED_DEMO=1`), `APP_URL`, the Traefik middleware names, and the telemetry service name
`aghour-api-staging`.

## One-time setup (on the node, as root)

1. **Cloudflare:** nothing for DNS, `*.dorfsys.com` is already proxied to the node. Put **Cloudflare Access**
   in front of `aghour-staging.dorfsys.com`: staging holds demo data and a super admin.
2. **Namespace and secret.** Argo CD would create the namespace, but the `db-migrate` hook needs the
   secret first:

   ```bash
   kubectl create namespace village-staging
   kubectl -n village-staging create secret generic village-env \
     --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 24)" \
     --from-literal=SECRET_KEY_BASE="$(openssl rand -hex 64)" \
     --from-literal=CRON_SECRET="$(openssl rand -hex 24)" \
     --from-literal=SUPER_ADMIN_PASSWORD="<pick one, not Password1>" \
     --from-literal=ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY="$(openssl rand -hex 16)" \
     --from-literal=ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY="$(openssl rand -hex 16)" \
     --from-literal=ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT="$(openssl rand -hex 16)"
   ```

   Generate new values: never copy production's. Leave out `FCM_SERVICE_ACCOUNT_JSON` (push is then a
   logged no-op, so staging cannot notify real phones) and every `SLACK_*` URL (Slack stays off), or
   point Slack at a test channel.
3. Deploy: `bin/deploy staging` (from a pushed commit, `DEPLOY_HOST=root@192.168.0.12` or on the node).
   It builds the image, commits `deploy/k8s` and `deploy/k8s-staging` to the `staging` branch and applies
   `deploy/argocd/staging` (the `village-staging` Application).

## Day to day

- **Every merge to `main` deploys to staging** (`.github/workflows/deploy-staging.yml`, same runner as
  production, no release; docs-only merges are skipped). Production is still a release (`deploy.yml`).
  Actions → Deploy staging → Run workflow redeploys main by hand.
- `bin/deploy staging` deploys the checked-out (pushed) commit from a laptop, the fallback when the runner
  is down.
- The `staging` *branch* is the manifests Argo CD applies, written only by `bin/deploy staging`; never push
  to it, and never make a workflow trigger on it.
- Reset the data: `kubectl -n village-staging delete pvc data-postgres-0`, after scaling `web` and
  `postgres` to 0; the next sync re-seeds.
- Point an Android build at it with the staging host; app and DorfSys flags are separate there too.

## DorfSys: staging talks to DorfSys staging, always

`config.yaml` sets `DORFSYS_API_URL=https://staging-api.dorfsys.com` (what `GET /api/v1/app_config` hands the
app) and `FEATURE_FLAGS_ENV=staging`, which selects the `staging:` section of `config/feature_flags.yml`:
`food_ordering` is open to every signed-in user there (production's user ids mean someone else in staging's
database). Production's rules are unchanged.

The secret needs its own keys, **never production's**, and DorfSys staging must hold the matching halves:

1. Make a pair (anywhere with the repo): `bin/rails dorfsys:token_key`. It prints `DORFSYS_TOKEN_KEY_ID`, the
   private key and the public key. Make a webhook secret: `openssl rand -hex 32`.
2. Put these in the staging secret. Write the private key on **one line** with `\n` for each line break, in a
   file on the node (mode 600, delete it afterwards):

   ```
   DORFSYS_TOKEN_KEY_ID=aghour-YYYYMMDD
   DORFSYS_TOKEN_PRIVATE_KEY=-----BEGIN EC PRIVATE KEY-----\n...\n-----END EC PRIVATE KEY-----\n
   DORFSYS_WEBHOOK_SECRET=<the hex>
   ```

   ```bash
   kubectl -n village-staging create secret generic village-env --from-env-file=/root/staging-dorfsys.env \
     --dry-run=client -o yaml | kubectl apply -f -   # adds these keys, keeps the others
   kubectl -n village-staging rollout restart deploy/web
   ```
3. In **DorfSys staging**: the public key under that `kid` in `AGHOUR_TOKEN_PUBLIC_KEYS`, the same webhook
   secret as `AGHOUR_EVENTS_SECRET`, and order events posted to
   `https://aghour-staging.dorfsys.com/api/v1/dorfsys/events`.
4. Check: sign in on staging, `POST /api/v1/dorfsys/token` answers `201` (not `403 feature_unavailable`), and
   the token is accepted by `GET https://staging-api.dorfsys.com/aghour/me/orders`.

Contract and claims: `docs/food-ordering.md`.
