# Chart conventions

These rules apply to every chart in this repository. CI enforces the ones
that can be checked mechanically; the rest are review criteria.

## Layout

- One directory per chart: `charts/<name>/`, where `<name>` is the chart
  name in `Chart.yaml` and the OCI artifact name under
  `oci://ghcr.io/axonwall/charts/<name>`.
- Each chart carries its own `README.md` (values contract, operator
  procedures, spike-gated/unverified flags) and `templates/NOTES.txt`.

## Versioning

- Chart `version` is SemVer and is **independent of `appVersion`** (the
  upstream application version). A chart-only fix bumps the chart version;
  an application upgrade bumps both as appropriate.
- **Any change to files under `charts/<name>/` must bump that chart's
  version** in the same PR. CI enforces this against the PR base.
- Published chart versions are immutable. Never re-push a version with
  different contents; bump instead. The monorepo pins exact chart versions
  in its `HelmChart` CRs, so a mutated version would silently change what
  deployed appliances run.
- Pre-1.0 charts may break values contracts on minor bumps; breaking
  changes must be called out in the chart README.

## Values

- `values.schema.json` is **mandatory** for every chart and must describe
  every value the templates consume. CI fails a chart without one.
- Required operator inputs default to empty and are validated
  **fail-closed**: rendering must fail with an actionable message when a
  required value or secret reference is missing or invalid. A chart that
  renders successfully with placeholder identity/security values is a bug.
- Values carry **secret references** (Secret name + key), never secret
  values. No secret material in `values.yaml`, CI values, templates, or
  logs.

## Secrets and credentials

- **No default credentials, anywhere.** No chart ships a sample password,
  a generated-at-render password that is not persisted, or an
  upstream-example credential. Secrets are operator-supplied or
  daemon-generated-and-persisted by the Axonwall monorepo, and the chart
  references them by name.
- Missing secret references fail the render (negative CI cases prove it).

## Images

- Every image is pinned by **versioned tag and digest**
  (`repository:tag@sha256:<digest>`). Floating tags (`latest`, bare OS
  tags) are not acceptable as the pin.
- Images are mirrored to `ghcr.io/axonwall/*` per
  [image-mirroring.md](image-mirroring.md); the chart's default repository
  may point upstream until the mirror exists, but the digest pin is what
  makes either source safe.
- CI verifies that each pinned digest actually resolves in its registry.

## Workload shape

- No `privileged: true`, no `hostNetwork`/`hostPID`/`hostIPC` unless a
  chart's README justifies it and the design record approves it. (FreeIPA
  explicitly forbids all of these; it runs under `hostUsers: false`.)
- Stateful identity/data workloads: one Helm release per server instance
  where the application replicates at the application layer — never
  `replicas: N` of identical stateful masters.
- Uninstall/disable **retains PVCs and secrets**
  (`helm.sh/resource-policy: keep`, StatefulSet PVC retention policy).
  Deleting identity data is a separate explicit operator action, never a
  side effect of `helm uninstall`.
- Resource requests are set from measured/spike sizing, not guessed
  minimal; stateful installs that OOM mid-install are worse than honest
  requests.

## Verification

- CI runs `helm lint` + `helm template` with positive CI values **and**
  negative cases (each fail-closed rule must actually fail the render).
- Chart verification in CI proves rendering only. Runtime behaviour on
  Axonwall's k3s is proven on hardware and labelled spike-gated until
  then — never claim live verification from a template render.
