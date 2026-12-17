# Deploy on release: self-hosted GitHub Actions runner

The node is not reachable from the internet, so GitHub cannot push to it. A GitHub Actions runner on
the node opens an **outbound** HTTPS long-poll to GitHub and picks up jobs from it; nothing listens for
inbound connections.

```
publish a release ──► GitHub queues the "Deploy" job
                        ▲  outbound long-poll (443)
            github-runner (systemd service on the k3s node)
                        │  bin/deploy, DEPLOY_HOST=local
                        ▼
     docker build → k3s ctr images import → commit the release to the `production` branch
     → Argo CD syncs it (deploy/argocd/README.md) → wait for the web rollout
     (Grafana restart only if alert rules changed)
```

- **Workflow:** `.github/workflows/deploy.yml`. Runs when a GitHub Release is published (merging to
  `main` does not deploy). It deploys only the latest release (not a pre-release or an older one),
  and only if its tag is on `main`. An image already on the node is not rebuilt. One deploy at a
  time: a release published during a deploy waits, and only the newest waiting one runs.
- **Same script as by hand:** the job runs `bin/deploy` with `DEPLOY_HOST=local`, so a laptop
  deploy over ssh (`make deploy`) still works and does exactly the same thing: keep it as the fallback
  when GitHub or the runner is down.
- **History:** Actions tab, the repo's *production* environment (Deployments), and the
  `production` branch's commits.
- **Write access:** the job's token has `contents: write`, only to push the `production` branch.

## Security: the repo is public

The runner can build images and change the cluster, so it is root on production. GitHub runs a
pull request's *own* workflow files, so a fork PR could add a job with `runs-on: self-hosted` and run
anything here. Before registering the runner:

1. **Settings → Actions → General → "Approval for running fork pull request workflows from
   contributors" → "Require approval for all external contributors".** Fork PR jobs then wait for
   a maintainer to approve them.
2. **Never approve a fork run that touches `.github/`**, or that you have not read. When in doubt,
   don't approve; nothing is lost.
3. **Never add `pull_request` / `pull_request_target` to `deploy.yml` or `deploy-staging.yml`** (the latter
   deploys every push to `main` to staging, see `deploy/k8s-staging/README.md`). Keep `permissions:
   contents: read`. If CI is added later, run it on GitHub-hosted runners (`ubuntu-latest`), never here.
4. Optionally, **Settings → Environments → production → Deployment branches: `main` only**.

## Install (once, on the node)

1. Get a registration token: **Settings → Actions → Runners → New self-hosted runner** (copy only the
   token from the `--token` line; it expires in an hour).
2. On the node:

   ```bash
   curl -fsSLO https://raw.githubusercontent.com/Village-Platform/backend/main/deploy/runner/setup.sh
   less setup.sh          # read it: it runs as root
   sudo bash setup.sh     # prompts for the token
   ```

   It creates the `github-runner` user (in the `docker` group, with a copy of the k3s kubeconfig),
   a sudoers rule for exactly `k3s ctr images import -` and `k3s ctr images ls -q`, downloads the
   latest `actions/runner` and checks its SHA-256, registers it with the label `village-prod`, and
   installs it as a systemd service. Re-running is safe.
3. The runner shows **Idle** under Settings → Actions → Runners. Test with **Actions → Deploy → Run
   workflow** (redeploys the latest release).

## Operate

```bash
systemctl status 'actions.runner.*'               # on the node
journalctl -u 'actions.runner.*' -f               # runner log; job logs are in the Actions tab
```

- **Roll back:** Actions → Deploy → Run workflow, `rollback_sha` = an image from `make deploy-status`
  (or `make rollback SHA=…` from the LAN).
- **Re-deploy:** Actions → Deploy → Run workflow with `rollback_sha` empty redeploys the latest
  release. To ship a newer commit, publish a release for it.
- **Stop deploying releases:** `sudo systemctl stop 'actions.runner.*'`, or disable the workflow in
  the Actions tab. Jobs queue on GitHub and expire after 24h.
- **Remove the runner:** in `/home/github-runner/actions-runner`, `sudo ./svc.sh uninstall`, then
  `sudo -u github-runner ./config.sh remove --token <removal token from the Runners page>`.
- **Re-register:** GitHub deletes a runner that has not connected for 14 days (or that someone
  removed under Settings → Runners). Re-run `sudo bash setup.sh` with a new token: it sees the
  deletion in the runner's log and registers again by itself. `--reregister` forces it, e.g. after
  moving to a new node. The token is only used to register; after that the runner authenticates with
  its own key (`.credentials*` in its directory), so the token's one-hour expiry does not matter.
- **Updates:** the runner updates itself; GitHub stops sending jobs to runners that fall too far
  behind, so do not pass `--disableupdate`.
- **Kubeconfig:** a copy of `/etc/rancher/k3s/k3s.yaml`. If k3s rotates its certificates, re-run
  `setup.sh` to refresh it.

## Known gaps

- **No tests before deploy.** There is no CI yet, and the suite has known failures (CLAUDE.md →
  Testing) that would block every deploy. When it is green, add a GitHub-hosted test job and make
  the deploy job `needs:` it.
- **Cluster-admin kubeconfig.** A ServiceAccount limited to the `village` namespace would be tighter, though `docker` group membership is root-equivalent anyway.
- **Builds share the node.** A Docker build competes with the app and the observability stack for
  memory on the same node.
