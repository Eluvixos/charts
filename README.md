# EluvixOS Helm charts

Own-written Helm charts for EluvixOS's enterprise (k3s) tier. Charts live in
this dedicated repository — not in the EluvixOS monorepo — so they can be
versioned, published, and if necessary abandoned without touching the
monorepo (design decision D1, 2026-12-12). The monorepo carries only
`HelmChart` CRs and `allowedHelmCharts` allowlist entries that pin chart
versions from here.

> **Nothing in this repo is production-proven yet.** The only chart,
> `freeipa`, is spike-gated: its runtime behaviour on EluvixOS's k3s is
> unverified until the D18 hardware spike reads out (see the chart index
> and the chart README). CI proves rendering and fail-closed validation
> only — never live behaviour.

## Publishing (OCI)

Charts are published as OCI artifacts to `oci://ghcr.io/eluvixos/charts`
by this repo's CI (`.github/workflows/publish.yaml`) on merge to `main`
and on `v*` tags. The workflow packages each chart under `charts/` and
pushes it as `oci://ghcr.io/eluvixos/charts/<name>`; a version that is
already in the registry is skipped, never overwritten. Pull a published
chart with, for example:

```sh
helm pull oci://ghcr.io/eluvixos/charts/freeipa --version <chart-version>
```

Container images are pinned by versioned tag **and** digest and mirrored
under `ghcr.io/eluvixos/*` (see [docs/image-mirroring.md](docs/image-mirroring.md);
first sync 2026-12-15, weekly scheduled sync thereafter). The mirror
package is public (anonymous pull verified 2026-12-15), so as of chart
0.1.3 the `freeipa` chart's default `image.repository` points at the
mirror, `ghcr.io/eluvixos/freeipa-server`, with the digest pin making
the bytes identical to upstream `quay.io/freeipa/freeipa-server`.

## Chart index

| Chart | Chart / app version | Status | Notes |
|---|---|---|---|
| [`freeipa`](charts/freeipa/) | 0.1.3 / 4.13.4 | **Spike-gated / unverified** | FreeIPA server (directory, Kerberos, DNS, CA), one Helm release per server. Runtime behaviour (`hostUsers: false`, cgroups, UDP exposure) is **not yet proven** on EluvixOS's k3s v1.32.3 — the hardware runtime spike (D18) gates any production claim. See the chart README. |
| enterprise mail | — | **Pending spike — no chart** | mailcow vs docker-mailserver is undecided (D14). No engine has been picked and no chart is scaffolded until the LDAP spike reads out. This row exists so the gap is explicit, not forgotten. |

## Versioning

- Chart `version` is SemVer and is **independent of `appVersion`** (the
  upstream application version): a chart-only fix bumps the chart
  version; an application upgrade bumps both as appropriate.
- Any change to files under `charts/<name>/` must bump that chart's
  version in the same PR; CI enforces this against the PR base.
- Published chart versions are immutable — never re-push a version with
  different contents. The monorepo pins exact chart versions in its
  `HelmChart` CRs, so a mutated version would silently change what
  deployed appliances run.
- Pre-1.0 charts may break values contracts on minor bumps; breaking
  changes must be called out in the chart README.

Full rules: [docs/chart-conventions.md](docs/chart-conventions.md).

## Abandonment policy

This repo exists so charts can be dropped cleanly:

- A chart that is no longer maintained is marked **deprecated** in its
  `Chart.yaml` (`deprecated: true`) and in the index above, with the reason
  and the last published version recorded. Deprecated charts are not
  deleted from the OCI registry while any released EluvixOS version pins
  them.
- Abandoning a chart never deletes operator data: charts here are written
  so uninstall/disable retains PVCs (and operator-supplied secrets are
  never chart-managed in the first place; see conventions), and data
  removal is always a separate, explicit operator action.
- If the whole enterprise tier is abandoned, this repo can be archived
  as-is; the monorepo drops its `HelmChart` CRs and allowlist entries and
  nothing else changes.

## Conventions

Every chart here follows [docs/chart-conventions.md](docs/chart-conventions.md):
one directory per chart, SemVer chart versions independent of `appVersion`,
mandatory `values.schema.json`, fail-closed secrets, no default credentials,
images pinned by digest.

## License

MIT — see [LICENSE](LICENSE). (Default taken at bootstrap; flip if wrong.)
