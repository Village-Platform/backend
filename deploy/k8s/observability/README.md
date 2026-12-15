# Observability

Metrics, traces, logs, dashboards and alerts for the API on the single-node k3s deployment
(`deploy/k8s`). Design and reasoning: issue #164.

The stack itself (OpenTelemetry Collector, Prometheus, Loki, Tempo, Grafana in the `observability`
namespace) is shared with DorfSys and lives in its own repo, **github.com/dorfsys/observability**,
with its own Argo CD Application. It names no service. This folder is Aghour's part, deployed into `village` by
its own Argo CD Application, `aghour-observability`, which follows `main` (no release needed), and found by the stack through labels and annotations (that repo's README,
"Plugging a service in"):

| What | Where | How the stack finds it |
|---|---|---|
| OTLP metrics and traces | `OTEL_EXPORTER_OTLP_ENDPOINT` in `../config.yaml` | the `village` namespace's `observability.dorfsys.com/telemetry` label (`../namespace.yaml`) |
| Log lines named `aghour-api` | the web pod's `observability.dorfsys.com/service-name` annotation (`../web.yaml`) | the collector reads every pod's logs |
| Dashboards, folder "Aghour" | `dashboards/*.json` → ConfigMap `aghour-dashboards` | label `grafana_dashboard`, annotation `grafana_folder` (`kustomization.yaml`) |
| Alert rules | `rules.yaml` → ConfigMap `aghour-alerting` | label `grafana_alert` |
| Postgres metrics | `postgres-exporter.yaml` | `prometheus.io/*` pod annotations; series carry `namespace="village"` |

Routing (Slack **#alerts**) and the node's own alerts (memory, disk) are the platform's, in that repo.

## Setup

The postgres-exporter signs in as a read-only `metrics` role (pg_monitor: statistics views, no table
data). Once, on the server:

```bash
PW=$(openssl rand -hex 24)
kubectl -n village exec postgres-0 -- psql -U village -d aghour_services_production \
  -c "CREATE ROLE metrics LOGIN PASSWORD '$PW'; GRANT pg_monitor TO metrics;"
kubectl -n village create secret generic postgres-exporter \
  --from-literal=DATA_SOURCE_NAME="postgresql://metrics:$PW@postgres.village.svc:5432/aghour_services_production?sslmode=disable"
```

(When moving from the old layout, copy the existing Secret from `observability` instead:
dorfsys/observability README, "Moving off village's repo".)

**External checks** (they still fire when the node is gone):

- An HTTP monitor on `https://aghour.dorfsys.com/up` (UptimeRobot, Better Stack…).
- A healthchecks.io check with period 1 day and grace 2 hours. Add its ping URL to the app's Secret
  and the reminders CronJob pings it after each successful run:
  `kubectl -n village patch secret village-env -p '{"stringData":{"HEALTHCHECK_URL":"https://hc-ping.com/..."}}'`

## Use

Grafana: https://grafana.dorfsys.com (admin password:
`kubectl -n observability get secret grafana-admin -o jsonpath='{.data.admin-password}' | base64 -d`).

Dashboards are in the **Aghour** folder:

- **Aghour · API (RED)**: rate, errors and latency by route; 30-day SLOs (99.5% non-5xx, 95% under
  500ms) and the error budget; Traefik vs Rails; requests by app version.
- **Aghour · Business**: the review queue (pending, oldest wait, review time), requests by plan and
  payment method, logins and sign-ups, notifications, the daily reminders job.
- **Aghour · Runtime & Infra**: Puma threads, DB pool, Ruby memory and GC; pods; node; Postgres;
  the collector itself and Prometheus' series count.
- **Aghour · Logs**: log volume by level and by service, errors and warnings, and all lines, with
  Namespace / Service filters and a regex search box.

Traces: **Explore → Tempo**, or from a Loki log line through its `trace_id`. Logs: **Aghour · Logs**,
or **Explore → Loki**. Labels: `service_name` (`aghour-api` for Rails, else the container name),
`k8s_namespace_name`, `k8s_pod_name`, `k8s_container_name`; filter levels with
`| detected_level="error"`. Rails writes its severity first on each line
(`config/environments/production.rb`), so its levels are exact; other containers' are Loki's guess.
Kept 30 days. Traefik access logs are not collected (Traefik is k3s-managed in `kube-system`, with
access logging off); its metrics cover request counts.

To import a dashboard into another Grafana: **Dashboards → New → Import**, upload the JSON from
`dashboards/` and pick a Prometheus datasource in the `datasource` variable.

## Change

- **A dashboard.** Edit the JSON in `dashboards/`, or edit in a scratch Grafana and paste the exported
  JSON over the file, keeping `uid` and the `${datasource}` variable. Merge: Argo CD applies the
  ConfigMap from `main` within a few minutes, no release (`deploy/argocd/README.md`), and Grafana
  picks it up within a minute. Provisioned
  dashboards are read-only in the UI on purpose: git is the source of truth. A new dashboard file
  also goes into `kustomization.yaml`.
- **An alert.** `rules.yaml`, then merge. Grafana reloads the rules by itself when the
  ConfigMap changes. Keep uids prefixed `aghour-` (they share one Grafana with DorfSys), and list a
  removed rule's uid under `deleteRules`, or it stays in Grafana.
- **Postgres queries.** Scope them with `namespace="village"`: DorfSys's databases export the same
  `pg_*` metrics into the same Prometheus.
- **A metric.** Declare it in `Observability::Metrics::DEFINITIONS` (`lib/observability/metrics.rb`)
  with the attribute keys it may carry, and record it with `Observability::Metrics.increment/record`.
  Attribute values must come from a closed set; an undeclared key raises in development and test.
  OTel names map to Prometheus by replacing `.` with `_` and adding the unit and `_total`
  (`aghour.reminders.runs` → `aghour_reminders_runs_total`, `…review.wait` in `s` → `…_seconds`).

## Alerts

All Grafana-managed (`rules.yaml`), sent to Slack **#alerts** by the shared stack's notification
policy (dorfsys/observability).

| Alert | Fires when |
|---|---|
| API has no ready pod | `web` has 0 available replicas for 2m |
| API 5xx ratio above 5% | over 10m, with at least 20 requests |
| API p95 latency above 1s | over 15m, with at least 20 requests |
| Threads waiting for a database connection | the pool has waiters for 5m |
| App is not exporting metrics | no app series for 10m (app or collector down) |
| Daily reminders did not run / failed | no successful run in 26h / any failed run |
| Subscription waiting for review over 24h | the oldest pending subscription is older than a day |
| Postgres is down | `pg_up` is 0 or missing for 2m |
| Pod restarting | more than 2 restarts in 30m in `village` |

The node (memory, disk) and the stack's own pods are watched by the platform's rules, folder
"Platform" (dorfsys/observability).

Sign-ups and sign-ins are not Grafana alerts: the app posts each one to Slack **#activity** as it
happens (`SlackActivity`, `SLACK_ACTIVITY_WEBHOOK_URL`).

"Daily reminders did not run" needs 26 hours of history: expect it once on the first day.

## Things to know

- **Cardinality.** The app's labels come from closed sets (routes, enums, error codes), with app
  versions trimmed to major.minor. The Infra dashboard shows `prometheus_tsdb_head_series`; the budget
  for this node is about 10k.
- **`max()`, not `sum()`, for business gauges.** Pending subscriptions, current subscriptions and
  visible firms are read from the database by every web pod. With two replicas, `sum()` doubles them.
- **Gauges cost queries.** Each export (30s) runs four `COUNT`s from the web pod, borrowing a pool
  connection for a few milliseconds.
- **Telemetry is off without `OTEL_EXPORTER_OTLP_ENDPOINT`** (development, test).
- **Monitoring shares the node.** If the node dies, Grafana dies with it. The uptime probe and
  healthchecks.io are the alerts that still work.
- **Logs start at the end.** A collector restart skips log lines rather than replaying them.
