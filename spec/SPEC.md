# EluvixOS Helm Charts (`Eluvixos/charts`) — System Specification

> **Governance Notice:** This specification is locked inside `spec/SPEC.md` (symlinked at `SPEC.md`) and verified by `repospec verify` and `repospec lint SPEC.md --strict`. In Code Mode, treat every invariant and worked example below as an immutable contract.

## 1. Purpose & Scope

`Eluvixos/charts` hosts own-written Helm charts for EluvixOS's enterprise k3s tier (`charts/eluvix-brain` and `charts/freeipa`), OCI publishing rules (`oci://ghcr.io/eluvixos/charts`), image mirroring metadata (`mirror/images.json`), and verification scripts (`scripts/check-chart-conventions.sh`, `scripts/verify-image-digests.py`). Every chart enforces fail-closed rendering via both `values.schema.json` and Helm template guards.

## 2. Core Capabilities & Requirements

1. **Chart Repository Conventions (`scripts/check-chart-conventions.sh`, `docs/chart-conventions.md`)**:
   - Every chart directory under `charts/` MUST include a `values.schema.json`, at least one positive fixture (`ci/*-values.yaml`), and negative fixtures (`ci/negative-*.yaml`) that MUST fail to render.
   - Any PR modifying files under `charts/<name>/` MUST bump `version` in `charts/<name>/Chart.yaml`. Published chart versions are immutable.
2. **`eluvix-brain` Chart Contract (`charts/eluvix-brain`, chart `0.1.2`, appVersion `2.0.0`)**:
   - **No Inline Secrets**: `values.schema.json` and `templates/deployment.yaml` MUST forbid inline secret keys (`ELUVIX_VAULT_MASTER_KEY`, `ELUVIX_SESSION_SECRET`, `ELUVIX_WATCHTALK_GATEWAY_SECRET`, `ELUVIX_ROUTER_API_KEY`, `ELUVIXOS_API_TOKEN`) inside `values.env`.
   - **Mandatory `existingSecret`**: `existingSecret` MUST be a non-empty Kubernetes Secret name mounted via `envFrom.secretRef` (default `eluvix-brain-secrets`).
   - **Digest-Pinned Image**: Image defaults to `ghcr.io/eluvixos/eluvix`, tag `"v2.0.0"`, digest `sha256:94f11910c7f81b2fc3323e2a5a04c99bd5966ad81a96742ab519863b021b2770`.
   - **SQLite WAL Safety**: `replicaCount > 1` with `persistence.enabled: true`, non-`ReadWriteOnce` `accessMode`, and RWX/network `storageClass` values matching `rwx|nfs|cephfs|gluster` MUST fail closed.
   - **Port Separation**: `service.apiPort` (`3590`) and `service.realtimePort` (`3591`) MUST NOT collide.
3. **`freeipa` Chart Contract (`charts/freeipa`, chart `0.1.3`, appVersion `4.13.4`)**:
   - **Digest-Pinned Image**: `values.schema.json` requires `image.digest` matching `^sha256:[0-9a-f]{64}$`. `charts/freeipa/values.yaml` pins `quay.io/freeipa/freeipa-server`, tag `almalinux-10-4.13.4`, digest `sha256:035af243cf96e80beb3babbf2dc6ff96113049622a6ca562c4002e0567f78178`. (Note: `mirror/images.json` tracks `ghcr.io/eluvixos/freeipa-server` and must stay aligned when images are re-pinned.)
   - **Topology & Secrets**: One Helm release per server (`mode: master` or `replica`; never `replicas: N`). Directory Manager and admin passwords MUST be provided via `secrets.dm` and `secrets.admin` Secret references (`secretRef`) and MUST NOT match.
   - **Spike-Gated Status**: `freeipa` runtime behavior under `hostUsers: false` on k3s remains explicitly spike-gated until hardware verification; CI proves template rendering and fail-closed validation only.

## 3. Worked Input/Output Examples

### Example 1: Positive Chart Lint and Render (`eluvix-brain`)

**Command / Input:**
```bash
helm lint charts/eluvix-brain -f charts/eluvix-brain/ci/default-values.yaml && \
helm template ci-eluvix-brain charts/eluvix-brain -f charts/eluvix-brain/ci/default-values.yaml > /dev/null
```

**Expected Output:**
```text
==> Linting charts/eluvix-brain
1 chart(s) linted, 0 chart(s) failed
```
Exit code: `0`.

### Example 2: Negative Render Fails Closed on Inline Secret

**Command / Input:**
```bash
helm template ci-eluvix-brain charts/eluvix-brain \
  -f charts/eluvix-brain/ci/negative-inline-secret-env.yaml
```

**Expected Output:**
Non-zero exit code (`1`) with error `values don't meet the specifications of the schema(s)` (`at '/env': 'not' failed`, and `templates/deployment.yaml` likewise fails on `ELUVIX_VAULT_MASTER_KEY` if schema validation is bypassed).

### Example 3: Positive Chart Lint and Render (`freeipa`)

**Command / Input:**
```bash
helm lint charts/freeipa -f charts/freeipa/ci/master-values.yaml && \
helm template ci-freeipa charts/freeipa -f charts/freeipa/ci/master-values.yaml > /dev/null
```

**Expected Output:**
```text
==> Linting charts/freeipa
1 chart(s) linted, 0 chart(s) failed
```
Exit code: `0`.

### Example 4: Chart Convention Check Against Base Commit

**Command / Input:**
```bash
./scripts/check-chart-conventions.sh origin/main
```

**Expected Output:**
Verifies every chart contains `values.schema.json` and any modified chart bumped its SemVer `version` in `Chart.yaml`. Exit code: `0`.

## 4. Edge & Error Cases

- Empty `existingSecret` (`charts/eluvix-brain/ci/negative-missing-secret.yaml`) MUST fail rendering.
- `replicaCount: 2` with SQLite persistence (`negative-multi-replica-sqlite.yaml`) or `storageClass: axonwall-zfs-rwx` (`negative-rwx-sqlite.yaml`) MUST fail rendering to prevent SQLite WAL corruption.
- `freeipa` negative fixtures (`negative-missing-secret.yaml`, `negative-same-dm-admin.yaml`, `negative-local-domain.yaml`, `negative-replica-no-otp.yaml`, `negative-small-pvc.yaml`) MUST all fail rendering.
- Modifying any file under `charts/<name>/` without bumping `Chart.yaml` `version` fails `scripts/check-chart-conventions.sh` with exit code `1`.

## 5. Anti-Erosion & Module Boundaries

- Each chart is self-contained under `charts/<name>/` with zero cross-chart template imports.
- Validation rules are enforced redundantly in `values.schema.json` (structural) and Helm templates (`fail` guards for cross-field invariants).
- Automation scripts (`scripts/check-chart-conventions.sh`, `scripts/verify-image-digests.py`, `scripts/mirror-sync.py`) keep single-purpose functions (`<= 80` lines target) and never commit secret values into `values.yaml` or `ci/*.yaml`.
