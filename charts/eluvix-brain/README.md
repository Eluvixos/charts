# eluvix-brain

Helm chart for **Eluvix Brain v2.0** (`https://github.com/Eluvixos/eluvix`), the Sovereign Multi-Tenant Personal & Executive AI Brain in the Three-Pillar EluvixOS architecture:

- **`:3590` HTTPS API & Web Cockpit** — same-port TLS auto-detection (`0x16` ClientHello), `426 Upgrade Required` on plaintext `/api/v1/*`, plaintext `HTTP` `/api/health` readiness/liveness probe, and WebAuthn passkey hardware approval gates (`ELUVIX_REQUIRE_WEBAUTHN=1`).
- **`:3591` WatchTalk WSS Voice & Push Multiplexer** — low-latency bidirectional voice/push stream (`/v1/voice`).
- **Three-Pillar Bridge** — pairs with `Eluvixos/router` (`ELUVIX_ROUTER_URL`, `:3588` Switchyard + PromptGuard/PrivacyGuard DLP) and `Eluvixos/eluvixos` (`ELUVIXOS_API_URL`, `:2966` Vigilante SOC & firewall telemetry plugin).

## Values & Security Contract

| Key | Default | Notes |
| :--- | :--- | :--- |
| `replicaCount` | `1` | Hard-fenced to `1` (`Recreate` strategy) when SQLite WAL persistence is enabled. |
| `image.repository` | `ghcr.io/eluvixos/eluvix` | Built by `Eluvixos/eluvix` `.github/workflows/ci-and-image.yml`. |
| `image.tag` | `"v2.0.0"` | Floating tags (`latest`, `main`, `master`) are rejected by `values.schema.json`. |
| `image.digest` | `""` | **Spike-gated**: pin `sha256:...` once `ghcr.io/eluvixos/eluvix` GHCR package visibility is public. |
| `persistence.storageClass` | `axonwall-zfs-local` | Must be a `ReadWriteOnce` local/block class; RWX/NFS classes fail closed to prevent SQLite WAL corruption. |
| `persistence.accessMode` | `ReadWriteOnce` | PVC carries `"helm.sh/resource-policy": keep` so disabling or uninstalling never deletes user memory/vault data. |
| `existingSecret` | `eluvix-brain-secrets` | Mandatory K8s `Secret` provisioned by `eluvixd` (`ELUVIX_VAULT_MASTER_KEY`, `ELUVIX_SESSION_SECRET`, `ELUVIX_WATCHTALK_GATEWAY_SECRET`, `ELUVIX_ROUTER_API_KEY`). |

## Observability (`0.2.0`)

- Probes split: liveness/startup `GET /api/health/live`, readiness `GET /api/health/ready` (503 with `degradedReasons` when router/Billama checks fail), paths values-driven under `observability.probes.*`. `/api/health` stays HTTP 200 with honest `status: degraded` for existing consumers.
- Optional `ServiceMonitor` (`observability.serviceMonitor.enabled`) scraping TLS `GET /api/metrics`; set `ELUVIX_METRICS_TOKEN` in `existingSecret` (inline `env` is rejected) and point `bearerTokenSecret` at it. Without the token the brain returns 404 for metrics.
- Optional `PrometheusRule` (`observability.prometheusRule.enabled`): `EluvixBrainDegraded` / `EluvixBrainDown`, `for` default `5m`. Alert routing (Alertmanager receiver, ntfy, Slack, PagerDuty) is an operator choice — the chart ships rules, not a receiver.
- Health transition alerts from the brain tick: registered alert webhooks (`health.degraded`/`health.recovered`) and/or ntfy when `NTFY_URL` + `ELUVIX_ALERT_NTFY_TOPIC` are set.

## Breaking Changes in `0.1.1`

- Replaced `persistence.storageClass: axonwall-zfs-rwx` with `axonwall-zfs-local` and added fail-closed RWX/multi-replica guards for SQLite WAL safety.
- Switched default `image.repository` from `localhost:5001/eluvix/brain` to `ghcr.io/eluvixos/eluvix` and `ELUVIX_ROUTER_URL` to `https://eluvix.eluvix.svc.cluster.local:3588`.
- Added mandatory `values.schema.json`, PVC `helm.sh/resource-policy: keep`, and non-root pod security contexts.
