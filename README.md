# Axonwall Helm charts

Own-written Helm charts for Axonwall's enterprise (k3s) tier. Charts live in
this dedicated repository — not in the Axonwall monorepo — so they can be
versioned, published, and if necessary abandoned without touching the
monorepo (design decision D1, 2026-12-12). The monorepo carries only
`HelmChart` CRs and `allowedHelmCharts` allowlist entries that pin chart
versions from here.

Charts are published as OCI artifacts to `oci://ghcr.io/axonwall/charts`
by this repo's CI on merge/tag. Container images are pinned by versioned
tag **and** digest and mirrored under `ghcr.io/axonwall/*`
(see [docs/image-mirroring.md](docs/image-mirroring.md)).

## Chart index

| Chart | Status | Notes |
|---|---|---|
| [`freeipa`](charts/freeipa/) | **Spike-gated / unverified** | FreeIPA server (directory, Kerberos, DNS, CA), one Helm release per server. Runtime behaviour (`hostUsers: false`, cgroups, UDP exposure) is **not yet proven** on Axonwall's k3s — the hardware runtime spike (D18) gates any production claim. See the chart README. |
| enterprise mail | **Pending spike — no chart** | mailcow vs docker-mailserver is undecided (D14). No engine has been picked and no chart is scaffolded until the LDAP spike reads out. This row exists so the gap is explicit, not forgotten. |

## Abandonment policy

This repo exists so charts can be dropped cleanly:

- A chart that is no longer maintained is marked **deprecated** in its
  `Chart.yaml` (`deprecated: true`) and in the index above, with the reason
  and the last published version recorded. Deprecated charts are not
  deleted from the OCI registry while any released Axonwall version pins
  them.
- Abandoning a chart never deletes operator data: charts here are written
  so uninstall/disable retains PVCs and secrets (see conventions), and
  data removal is always a separate, explicit operator action.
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
