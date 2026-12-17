# Argo CD: GitOps for the k3s node

Argo CD applies everything that runs in the `village` namespace. (It also runs the shared
`observability` stack, whose Application lives in github.com/dorfsys/observability.) It polls GitHub
from the node (outbound only), so it works although the node takes no inbound connections.

```
merge to main
  └─► GitHub Actions runner on the node (deploy/runner/README.md)
        bin/deploy: docker build → k3s ctr images import
                    → commit deploy/k8s (+ image tag) to `production`
                    → ask Argo CD to refresh, wait for the sync and the web rollout
  └─► Argo CD (argocd namespace) syncs `production` into the cluster, and undoes hand edits
```

## Branches

- **`main`:** what we develop. Its `deploy/k8s/kustomization.yaml` `newTag` is **not** what is live.
- **`production`:** written only by `bin/deploy`. It holds `deploy/k8s` with the live image tag, nothing
  else. Its history is the deploy history (`Deploy <sha> from <sha>:
  <subject>`, `Roll back to <sha>`). Argo CD's Applications point here, never at main.
- Protect it: **Settings → Rules → New branch ruleset** on `production`, restricting updates and
  deletions with a bypass for admins and GitHub Actions only.

## Applications (`apps/`)

| App | Path on `production` | Namespace |
|-----|----------------------|-----------|
| `village` | `deploy/k8s` | `village` |
| `village-staging` | `deploy/k8s-staging` on **`staging`** | `village-staging` |

`village-staging` is applied by `bin/deploy staging` only (setup in `deploy/k8s-staging/README.md`); the `staging`
branch is written only by that command, like `production`.

| App | Path on **`main`** | Namespace |
|-----|----------------------|-----------|
| `aghour-observability` | `deploy/k8s/observability` | `village` |

- Automated sync with **self-heal**: a `kubectl edit` is reverted within minutes. Change git instead.
- **No pruning.** A resource removed from git shows as *OutOfSync* rather than being deleted, so
  a bad commit cannot delete Postgres or a chart with its volume. Delete such resources by hand
  (or with the UI's Sync → Prune) after checking.
- Secrets (`village-env`, `postgres-exporter`, …) are not in git and Argo CD never touches them.
- Dashboards, alert rules and the postgres-exporter (`deploy/k8s/observability/`) are
  `aghour-observability`, which follows **main**, not `production`: a merge is live within Argo CD's
  poll (about 3 minutes), no release. The shared Grafana reloads dashboards and rules by itself.

## Install

Nothing to run by hand: `bin/deploy` applies `install/` (a k3s `HelmChart`, chart `argo-cd`) and then
`apps/` on every deploy, so the first deploy after this is merged installs Argo CD, creates the
`production` branch and hands the running workloads over to Argo CD. The first deploy is slow: images
are pulled and the chart installs before the Applications can sync.

Trimmed for a 2 GB node: no Dex (SSO), notifications or ApplicationSet controller, one replica each;
requests about 350 MiB, limits about 1.1 GiB. Check headroom first: `kubectl top nodes`.

## UI

`https://argocd.dorfsys.com` (Traefik ingress, TLS at Cloudflare, like Grafana): add the DNS record in
Cloudflare. The login page is public and the admin can sync anything to production, so **put
Cloudflare Access in front of it**, or skip the DNS record and use a port-forward from the LAN:

```bash
ssh -L 8080:127.0.0.1:8080 root@HOST 'kubectl -n argocd port-forward svc/argocd-server 8080:80'
# user admin, password:
ssh root@HOST "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d"
```

Change the password after the first login (User Info → Update password), then delete
`argocd-initial-admin-secret`. The UI's pod exec is off (`exec.enabled: false`).

## Operate

```bash
kubectl -n argocd get applications                      # sync and health
bin/deploy status                                       # adds pods, the running image, images on the node
bin/deploy rollback SHA                                 # or Actions → Deploy → Run workflow
```

- **Roll back** commits the old tag to `production` (the image must still be on the node); the
  manifests stay as they are.
- **Stuck sync:** the Application's events in the UI, or `kubectl -n argocd describe application village`.
- **Pause Argo CD** (for hand-debugging): `kubectl -n argocd patch application village --type merge
  -p '{"spec":{"syncPolicy":{"automated":null}}}'`; the next deploy's `apps/` apply turns it back on.
- **Upgrade Argo CD:** bump `version:` in `install/argocd.yaml` and merge.
