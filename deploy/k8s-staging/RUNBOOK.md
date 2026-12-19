# Staging runbook: build it again from nothing

Everything done to create `aghour-staging.dorfsys.com` (2026-12-18), in order, so it can be replayed after
a node rebuild or a deleted namespace. What each piece is, and why, is in `README.md`. Commands marked
**laptop** run in this repo on `main`; **node** ones run as root on 192.168.0.12 (`ssh root@192.168.0.12`).

Prerequisites: the node's runner and Argo CD are installed (`deploy/runner/README.md`,
`deploy/argocd/README.md`), the shared DorfSys staging exists (namespace `dorfsys-staging`, repo
`dorfsys-gitops`), and Cloudflare proxies `*.dorfsys.com` to the node (nothing to add for DNS).

## 0. Check the node has room

```bash
ssh root@192.168.0.12 'kubectl top nodes; kubectl describe node | grep -A8 "Allocated resources"; df -h / | cat; free -h'
```

Staging needs about 0.3 CPU and 1 GB at rest, a 5 Gi volume, and a 1 GB spike during migrations. Disk
fills before RAM does.

## 1. Code (already in main, listed for orientation)

| What | Where |
|---|---|
| Overlay on production's manifests | `deploy/k8s-staging/` (namespace, host, demo seeds, `DORFSYS_API_URL`) |
| Argo CD Application, follows the `staging` branch | `deploy/argocd/staging/` (applied only by `bin/deploy staging`) |
| `bin/deploy staging` | builds HEAD, commits the overlay to the `staging` branch, applies the Application |
| Deploy on every merge to main | `.github/workflows/deploy-staging.yml` (runner label `village-prod`, environment `staging`) |
| Staging flags | `/admin/feature_flags` on staging (`food_ordering`: tick "for everyone") |
| DorfSys credentials script | `deploy/k8s/setup-dorfsys-keys.sh staging` |
| Aghour → DorfSys link script | `deploy/k8s-staging/link-dorfsys-staging.sh` |

## 2. Namespace and secret (node)

The `db-migrate` hook needs the secret before the first sync, so create both by hand. Save the admin
password this prints: it is shown once (read it back later with the command in step 8).

```bash
ssh root@192.168.0.12 'set -e
kubectl create namespace village-staging
ADMIN_PW=$(openssl rand -base64 18 | tr -d "/+=")
kubectl -n village-staging create secret generic village-env \
  --from-literal=POSTGRES_PASSWORD="$(openssl rand -hex 24)" \
  --from-literal=SECRET_KEY_BASE="$(openssl rand -hex 64)" \
  --from-literal=CRON_SECRET="$(openssl rand -hex 24)" \
  --from-literal=SUPER_ADMIN_PASSWORD="$ADMIN_PW" \
  --from-literal=ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY="$(openssl rand -hex 16)" \
  --from-literal=ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY="$(openssl rand -hex 16)" \
  --from-literal=ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT="$(openssl rand -hex 16)"
echo "Staging admin password: $ADMIN_PW"'
```

Never copy production's values. Leave out `FCM_SERVICE_ACCOUNT_JSON` (push is then a logged no-op, so staging
cannot notify real phones) and every `SLACK_*` URL (Slack stays off).

## 3. First deploy (laptop)

Either merge anything to `main` (the workflow deploys staging), run **Actions → Deploy staging → Run
workflow**, or from a pushed commit:

```bash
DEPLOY_HOST=root@192.168.0.12 bin/deploy staging
```

The first run is slow (image build, new Argo CD Application). On an empty database `db:prepare` also
loads the seeds: the super admin (phone `01017102923`), the categories, and, because `SEED_DEMO=1`, the
real Aghour places. Check:

```bash
ssh root@192.168.0.12 'kubectl -n village-staging get pods; kubectl -n village-staging logs job/db-migrate --tail=20'
curl -s https://aghour-staging.dorfsys.com/api/v1/app_config | head -c 300
```

## 4. DorfSys credentials, Aghour side (laptop)

```bash
deploy/k8s/setup-dorfsys-keys.sh staging
```

Makes the ES256 pair and webhook secret, patches `DORFSYS_TOKEN_KEY_ID`, `DORFSYS_TOKEN_PRIVATE_KEY` and
`DORFSYS_WEBHOOK_SECRET` into `village-staging/village-env`, restarts web. Refuses if a key exists
(`ROTATE=1` to replace it: give DorfSys the new public key beside the old one first).

## 5. DorfSys credentials, DorfSys side (node)

DorfSys staging reads the `dorfsys-env` Secret in `dorfsys-staging` (nothing in git). This copies the
public key, the events URL and the webhook secret across on the node and restarts its api:

```bash
ssh root@192.168.0.12 'bash -s' < deploy/k8s-staging/link-dorfsys-staging.sh
```

Do it by hand instead with `AGHOUR_TOKEN_PUBLIC_KEYS='{"<kid>": "<public key PEM>"}'` (the pem from
`bin/rails dorfsys:token_public_key`), `AGHOUR_EVENTS_URL=https://aghour-staging.dorfsys.com/api/v1/dorfsys/events`
and `AGHOUR_EVENTS_SECRET` = Aghour's `DORFSYS_WEBHOOK_SECRET`.

## 6. Check the chain (laptop)

```bash
pw=$(ssh root@192.168.0.12 "kubectl -n village-staging get secret village-env -o jsonpath='{.data.SUPER_ADMIN_PASSWORD}' | base64 -d")
B=https://aghour-staging.dorfsys.com/api/v1
T=$(curl -s -X POST $B/auth/login -H 'Content-Type: application/json' -d "{\"phone\":\"01017102923\",\"password\":\"$pw\"}" | python3 -c "import sys,json;print(json.load(sys.stdin)['data']['token'])")
D=$(curl -s -X POST $B/dorfsys/token -H "Authorization: Bearer $T" | python3 -c "import sys,json;print(json.load(sys.stdin)['data']['token'])")
curl -s -w '\nHTTP %{http_code}\n' https://staging-api.dorfsys.com/aghour/me/orders -H "Authorization: Bearer $D"
```

Expect `{"orders":[],"next_before":null}` and `HTTP 200`. A `401` from DorfSys means it does not hold the
public key under that `kid` (step 5) or its api was not restarted; `403 feature_unavailable` from the token
endpoint means `food_ordering` is not switched on, or not open to this user, at staging's `/admin/feature_flags`.

## 7. Cloudflare Access (browser)

Zero Trust → Access → Applications → Add a self-hosted application, host `aghour-staging.dorfsys.com`,
a policy allowing only the team's emails. Do this before sharing the URL: staging has demo data and a
super admin, and this repository is public.

## 8. Day to day

```bash
# the admin password again
ssh root@192.168.0.12 "kubectl -n village-staging get secret village-env -o jsonpath='{.data.SUPER_ADMIN_PASSWORD}' | base64 -d; echo"
# why a deploy failed
ssh root@192.168.0.12 'kubectl -n village-staging get pods; kubectl -n village-staging logs job/db-migrate --tail=30; kubectl -n argocd get applications'
```

- Dashboard login: `https://aghour-staging.dorfsys.com/admin`, phone `01017102923`, the password above, then an
  authenticator code (`REVIEWER_MFA_MODE=required`).
- `SUPER_ADMIN_PASSWORD` is only read by the seeds, on the first boot of an empty database.
- Reset the data: scale `web` and `postgres` to 0, `kubectl -n village-staging delete pvc data-postgres-0`,
  scale back (Argo CD self-heals the replicas), and the next sync re-seeds. Argo CD never prunes, so a
  deleted namespace is recreated by re-running steps 2 to 5.
- Tear down: delete the Application (`kubectl -n argocd delete application village-staging`), then the
  namespace. Delete the `staging` branch last.

## Things that went wrong, so they are not repeated

- A full laptop disk stops every command (Claude Code could not create its temp files). Free space before
  starting; the Yarn, Go, pip and Trivy caches are safe to clear.
- `bin/deploy` failed on a first deploy because `running_image` died on a missing Deployment; it now
  tolerates that.
- The shared flag rules name production user ids, which mean other people in staging's database; staging
  has its own `staging:` section.
- Do not make a workflow trigger on the `staging` branch: it is `bin/deploy`'s output and would loop.
