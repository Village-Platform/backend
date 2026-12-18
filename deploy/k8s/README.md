# Single-node k3s deployment

One VM (Ubuntu 24.04) running k3s, with Docker used only to build the image.

| Piece | How |
|-------|-----|
| App | `web` Deployment (1 replica), image built on the node and imported into k3s containerd (`imagePullPolicy: Never`) |
| Database | `postgres` StatefulSet, `postgres:16`, 5Gi `local-path` volume on the node's disk |
| Ingress | Traefik (bundled with k3s) on the node's port 80 → `web` Service |
| Migrations / seeds | `db-migrate` Job, an Argo CD Sync hook (`migrate.yaml`): runs `db:prepare_locked` once per sync, after Postgres and before `web` rolls out. Web pods never migrate (`DB_PREPARE_ON_BOOT=0`) |
| Files | `database` Active Storage service (PostgreSQL), so the web pod stays stateless |
| Background jobs | Solid Queue, in the primary database, run inside Puma (`SOLID_QUEUE_IN_PUMA=1` in `config.yaml`): push notifications and scheduled campaigns |
| Marketplace expiry | `listing-expiry` `CronJob` at 03:00 Cairo, curls `/internal/cron/listing_expiry` with `CRON_SECRET`: expires listings, sends the 3-day reminders, then pings `HEALTHCHECK_URL` |
| Backups | `db-backup` `CronJob` at 03:00 and 15:00 Cairo: `pg_dump`, encrypted by rclone, to Cloudflare R2, each run reported to Slack (see **Backups**) |

## Secrets

Never committed. On the server they live in `/root/village-secrets.env` (mode 600) and are loaded with:

```bash
kubectl -n village create secret generic village-env --from-env-file=/root/village-secrets.env \
  --dry-run=client -o yaml | kubectl apply -f -
```

Keys: `SECRET_KEY_BASE`, `CRON_SECRET`, `POSTGRES_PASSWORD`, `SUPER_ADMIN_PASSWORD`, `FCM_SERVICE_ACCOUNT_JSON`,
`SLACK_ACTIVITY_WEBHOOK_URL`, `SLACK_DORFSYS_ACTIVITIES_WEBHOOK_URL` and `SLACK_ALERTS_WEBHOOK_URL` (Slack #activity /
#dorfsys-activities / #alerts, `SlackActivity`; optional, nothing is posted to a channel without its URL)
(the **production** Firebase project's service-account key, as one line of JSON; without it pushes are skipped).
`R2_ENDPOINT`, `R2_BUCKET`, `R2_ACCESS_KEY_ID`, `R2_SECRET_ACCESS_KEY`, `BACKUP_PASSPHRASE` and the optional
`BACKUP_HEALTHCHECK_URL` drive the database backup (see **Backups**).
`DORFSYS_TOKEN_PRIVATE_KEY` and `DORFSYS_TOKEN_KEY_ID` sign the tokens signed-in users show DorfSys to
order food (`docs/food-ordering.md`; without them nobody can order). Make a pair with
`bin/rails dorfsys:token_key`, put the private key on **one line** with `\n` for each line break (an env
file holds no multi-line values), and give DorfSys the public key under that key id
(`bin/rails dorfsys:token_public_key` prints it again). `deploy/k8s/setup-dorfsys-keys.sh production` (or
`staging`) does all of it from your laptop: key pair and webhook secret into the Secret and
`/root/village-secrets.env`, a web restart, and the values for DorfSys. To rotate, give DorfSys the new public key beside
the old one first, then change ours. `DORFSYS_WEBHOOK_SECRET` checks the order events DorfSys posts to
`/api/v1/dorfsys/events`: at least 32 random characters (`openssl rand -hex 32`), the same value as
DorfSys's `AGHOUR_EVENTS_SECRET`. Without it every event is refused with `401` and DorfSys retries for
24 hours.
`SUPER_ADMIN_PASSWORD` is only read by the seeds, i.e. on the first boot against an empty database.
`FIREBASE_WEB_API_KEY`, `FIREBASE_PROJECT_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_WEB_APP_ID`,
`FIREBASE_VAPID_KEY` turn on dashboard web push (`Admin::PushHelper`; it stays off while any is missing).
`ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `…_DETERMINISTIC_KEY`, `…_KEY_DERIVATION_SALT` encrypt reviewer
TOTP secrets: keep an offline copy, since losing or changing them locks every enrolled reviewer out.
`ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY` and
`ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT` (from `bin/rails db:encryption:init`) are required while
`REVIEWER_MFA_MODE` is not `off`: the pod refuses to boot without them. Keep an offline copy — losing
them makes the stored TOTP secrets unreadable.

## Deploy a new version

**Merging to `main` deploys it:** a self-hosted GitHub Actions runner on the node long-polls GitHub
and runs `bin/deploy` locally (`.github/workflows/deploy.yml`, setup and security in
[`deploy/runner/README.md`](../runner/README.md)). That builds the image and commits the release to
the `production` branch, which Argo CD applies ([`deploy/argocd/README.md`](../argocd/README.md)).
Roll back from Actions → Deploy → Run workflow. Do not `kubectl apply` or `kubectl edit` these
resources: Argo CD reverts it.

By hand from the LAN (the fallback, same script): set `DEPLOY_HOST=root@<server ip>` in `.env`,
commit and push, then:

```bash
make deploy                    # bin/deploy: build HEAD on the server, publish, wait for Argo CD
make deploy-status             # pods, Argo CD apps, running image, images kept on the node
make rollback SHA=<short sha>  # any image still listed by deploy-status
```

`bin/deploy` refuses uncommitted or unpushed changes (it ships `git archive HEAD`), skips the build when
the image is already on the node, and writes `newTag` only on the `production` branch, so
`kustomization.yaml` on main does not track what is live: `git show origin/production:deploy/k8s/kustomization.yaml` does.

## Migrations

Each Argo CD sync runs the `db-migrate` Job before it touches `web` (sync waves: postgres 0, the Job 1,
web 2). If the migration fails, the sync stops there: the running web pod keeps serving, PostgreSQL rolls
the failed migration back, and `bin/deploy` fails. Read why with `kubectl -n village logs job/db-migrate`,
fix it, and deploy again.

The old web pod is still serving while the new schema goes in, so each migration must work with the code
that is already running. Add a column or table in one release; rename or drop one only after a release
that no longer uses it. A rollback (`make rollback`) runs the older image's `db:prepare`, which migrates
nothing down: the schema stays at the newer version, which is why migrations must stay compatible.

The Job also runs on syncs that change nothing (self-heal, a manual sync). With nothing pending,
`db:prepare` does nothing.

## Useful commands

```bash
kubectl -n village get pods
kubectl -n village logs deploy/web -f
kubectl -n village exec -it deploy/web -- bin/rails console
kubectl -n village create job --from=cronjob/listing-expiry listing-expiry-manual
kubectl -n village logs job/db-migrate                # the last migration run
kubectl -n village create job --from=cronjob/db-backup backup-manual
kubectl -n village exec postgres-0 -- pg_dump -U village aghour_services_production > backup.sql
```

## Backups

`backup.yaml` runs every 12 hours, at 03:00 and 15:00 Cairo. It runs `pg_dump -Fc`, checks the dump with `pg_restore --list`,
and uploads it to R2 through an rclone `crypt` remote, so the bucket only ever holds ciphertext. The
dump includes uploaded files, because Active Storage keeps them in PostgreSQL. Every run's file goes to
`daily/aghour-<UTC time>.dump.bin`, and the Sunday 03:00 run is also copied to `weekly/`.

Every run posts to Slack #activity (`SLACK_ACTIVITY_WEBHOOK_URL`): 💾 with the file name and size, or ❌ on
failure, which also goes to #alerts. A failed run is not retried; the next one is 12 hours later.

**Keep `BACKUP_PASSPHRASE` somewhere other than this node** (a password manager). It is the only way to
read a backup, and the node is exactly what a backup must survive. The same goes for the Active Record
encryption keys: a restored database is no use to reviewers without them.

### One-time setup (Cloudflare dashboard → R2)

1. Create a bucket, e.g. `aghour-db-backups` (location hint: Eastern Europe). Keep public access off.
2. Under the bucket's **Settings → Object lifecycle rules**, add: prefix `daily/`, delete after 14 days;
   prefix `weekly/`, delete after 90 days.
3. Optional but recommended: a **Bucket lock rule** on the same prefixes (e.g. 7 days). Then even someone
   holding the API token cannot delete recent backups.
4. **R2 → Manage API tokens → Create API token**: permission *Object Read & Write*, applied to this one
   bucket only. Note the Access Key ID, the Secret Access Key and the S3 endpoint
   (`https://<account id>.r2.cloudflarestorage.com`).
5. Optional: create a healthchecks.io check with a 12-hour period and about 2 hours of grace. It catches
   runs that stop happening at all, which Slack cannot report.
6. Add the keys with `setup-backup-secrets.sh`. It cleans the file, asks for the token with input hidden,
   generates the passphrase, reloads the Secret and checks the token against R2. Re-run it to rotate the token:

   ```bash
   scp deploy/k8s/setup-backup-secrets.sh root@<server ip>:/root/
   ssh -t root@<server ip> bash /root/setup-backup-secrets.sh
   ```

   It writes these keys to `/root/village-secrets.env`:

   ```bash
   R2_ENDPOINT=https://<account id>.r2.cloudflarestorage.com
   R2_BUCKET=aghour-db-backups
   R2_ACCESS_KEY_ID=...
   R2_SECRET_ACCESS_KEY=...
   BACKUP_PASSPHRASE=...        # openssl rand -base64 32, and save it off the node
   BACKUP_HEALTHCHECK_URL=https://hc-ping.com/<uuid>
   ```

7. Run it once by hand and check the logs:

   ```bash
   kubectl -n village create job --from=cronjob/db-backup backup-manual
   kubectl -n village logs job/backup-manual -c dump
   kubectl -n village logs job/backup-manual -c upload
   ```

Changing `BACKUP_PASSPHRASE` later does not re-encrypt old files. Keep the old passphrase until they expire.

### Restore

On any machine with `rclone` and PostgreSQL 16 client tools, describe the remote with the same values:

```bash
export RCLONE_CONFIG_R2_TYPE=s3 RCLONE_CONFIG_R2_PROVIDER=Cloudflare RCLONE_CONFIG_R2_NO_CHECK_BUCKET=true
export RCLONE_CONFIG_R2_ENDPOINT=... RCLONE_CONFIG_R2_ACCESS_KEY_ID=... RCLONE_CONFIG_R2_SECRET_ACCESS_KEY=...
export RCLONE_CONFIG_ENC_TYPE=crypt RCLONE_CONFIG_ENC_REMOTE=r2:aghour-db-backups
export RCLONE_CONFIG_ENC_FILENAME_ENCRYPTION=off RCLONE_CONFIG_ENC_DIRECTORY_NAME_ENCRYPTION=false
export RCLONE_CONFIG_ENC_PASSWORD="$(printf %s '<BACKUP_PASSPHRASE>' | rclone obscure -)"

rclone lsl enc:daily                                        # newest last
rclone copyto enc:daily/aghour-<time>.dump ./aghour.dump    # name without .bin, decrypted on the way
```

Test it locally against a throwaway database:

```bash
createdb -h localhost -p 5434 -U postgres restore_check
pg_restore -h localhost -p 5434 -U postgres -d restore_check --no-owner aghour.dump
psql -h localhost -p 5434 -U postgres -d restore_check -c "select count(*) from users"
```

Into production, overwriting what is there. Stop the web pod first so nothing writes during the
restore. Argo CD restores the replica count by self-heal, so turn off auto-sync for the app first:

```bash
kubectl -n village scale deploy/web --replicas=0
kubectl -n village exec -i postgres-0 -- \
  pg_restore -U village -d aghour_services_production --clean --if-exists --no-owner < aghour.dump
# then turn auto-sync back on; Argo CD scales web back up
```

## Known gaps

- `aghour.dorfsys.com` is proxied by Cloudflare, which terminates TLS. Because `ASSUME_SSL` treats
  every request as HTTPS, Rails never redirects plain HTTP itself: keep Cloudflare's
  "Always Use HTTPS" on. Use SSL mode Full (strict) with a Cloudflare Origin Certificate so the
  Cloudflare → origin leg is encrypted too, and firewall ports 80/443 to Cloudflare's IP ranges.
- Backups run every 12 hours, so up to 12 hours of data can be lost. Nothing checks restores automatically:
  restore one by hand now and then (**Backups → Restore**).
- No registry: the image exists only on this node.
