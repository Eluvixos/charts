# freeipa chart

FreeIPA server for Axonwall's enterprise k3s tier: directory (389 DS),
Kerberos, integrated BIND DNS (optional), Dogtag CA (mode-selectable).
Own-written chart around the official `quay.io/freeipa/freeipa-server`
image, pinned by versioned tag + digest.

> **Spike-gated / unverified.** Runtime behaviour under `hostUsers: false`
> on Axonwall's k3s v1.32.3 (UserNamespacesSupport gate, containerd
> writable cgroups, idmapped PVC mounts, UDP 88/464 exposure, exact
> capability set, install-options file mechanics, replica-join argv,
> backup-from-shared-/data) is **not proven** until the D18 hardware
> spike reads out. CI proves rendering and fail-closed validation only.
> If the spike fails outright, FreeIPA waits — no privileged/hostNetwork
> workaround will be bent into this chart.

## Shape

- **One Helm release per FreeIPA server**, `mode: master|replica`.
  Replication is FreeIPA multi-master (bilateral LDAP + Dogtag
  agreements), never `replicas: N`. Super mode = 3 replicas, ≥2 with CA;
  2 replicas is explicitly degraded (CA SPOF).
- StatefulSet (fixed 1 replica, `OnDelete` updates — image bumps are
  stateful migrations), headless + ClusterIP Services, one RWO PVC
  (≥20Gi, default `axonwall-zfs-local`) at `/data`, anti-affinity +
  topology spread across nodes by shared app label.
- `hostUsers: false`; **no privileged, no hostNetwork/hostPID/hostIPC**.
  `SYS_ADMIN` capability inside the user namespace for systemd
  (spike-gated, tighten if the spike allows).
- Dogtag internal ports (7389/8443/9443) are never exposed.
- Uninstall/disable **retains PVC and secrets**
  (`helm.sh/resource-policy: keep` + PVC retention policy). Identity
  data deletion is a separate explicit operator action.
- Probes: startup probe tolerates slow Dogtag install (~15 min);
  readiness checks LDAP bind path + Kerberos TCP + HTTPS; liveness is
  LDAP TCP.

## Values contract (monorepo interface)

The Axonwall monorepo emits `HelmChart` CR values against exactly these
keys; renaming one is a breaking chart change.

| Key | Default | Meaning |
|---|---|---|
| `mode` | `master` | `master` (first server) \| `replica` (join existing realm) |
| `realm` | *(required)* | Permanent Kerberos realm, uppercase, never `.LOCAL` |
| `domain` | *(required)* | Permanent DNS domain, real subdomain or `home.arpa`, never `.local` |
| `fqdn` | *(required)* | This server's permanent FQDN, must be under `domain` |
| `image.repository` | `quay.io/freeipa/freeipa-server` | Mirror to `ghcr.io/axonwall/freeipa-server` once synced |
| `image.tag` | `almalinux-10-4.13.4` | Versioned tag; floating tags forbidden |
| `image.digest` | `sha256:b2428a76…` | Manifest digest, verified vs quay.io 2026-12-12, CI re-verifies |
| `secrets.dm.name` / `.key` | *(required)* / `password` | Secret ref: Directory Manager password |
| `secrets.admin.name` / `.key` | *(required)* / `password` | Secret ref: admin password (must differ from DM) |
| `replica.masterFqdn` | *(replica: required)* | Existing server to join from |
| `replica.otpSecretRef.name` / `.key` | *(replica: required)* / `otp` | Secret ref: one-time join password |
| `replica.setupCa` | `true` | Install Dogtag CA replica |
| `dns.enabled` | `true` | Integrated BIND identity zone |
| `dns.forwarders` | `[]` | BIND forwarders; empty = none |
| `ca.mode` | `integrated` | `integrated` \| `external` \| `ca-less` |
| `ca.external.signer` | *(external: required)* | Signing CA name; `mkcert` refused (see below) |
| `ca.external.chainSecretName` | *(external: required)* | Secret: `ipa-ca.crt`, `ca-chain.crt` |
| `ca.caLess.leafSecretName` | *(ca-less: required)* | Secret: `http.crt/.key`, `ldap.crt/.key`, `ca.crt` |
| `persistence.size` | `20Gi` | ≥20Gi enforced |
| `persistence.storageClass` | `axonwall-zfs-local` | RWO class |
| `resources` | req 2 CPU / 4Gi, lim 4 / 8Gi | Dogtag install floor |
| `backup.enabled` | `false` | ipa-backup CronJob |
| `backup.schedule` | `17 3 * * *` | Cron schedule |
| `backup.destination` | *(enabled: required)* | Operator upload URL (PUT) |
| `backup.encryptionKeySecretRef` | *(enabled: required)* | Secret ref: archive passphrase |
| `backup.retention` | `7` | Local archives kept |

Plus `affinity.antiAffinity`, `topologySpread.*`, `service.*`,
`networkPolicy.enabled`, `commonLabels/Annotations`, `nodeSelector`,
`tolerations`, `image.pullPolicy/pullSecrets` — see `values.yaml`.

Secrets are **references only**. No default credentials exist; missing
references fail the render (negative CI cases prove each rule).

## CA modes (D10 matrix)

| Mode | Who signs | Renewal | Position |
|---|---|---|---|
| `integrated` (default) | Dogtag self-signed root | certmonger + CA renewal master | Default; ≥2 CA replicas in HA |
| `external` | Operator's real CA signs IPA CSR into a sub-CA cert (`CA:true`) | Operator CSR round-trip | Corporate-PKI chaining. **mkcert cannot do this** (leaf-only, root pathlen 0) — `ca.external.signer: mkcert` is refused at render with an explanation |
| `ca-less` | Operator-supplied leaf certs | Operator, untracked | Lab/small only; mkcert-minted leaves acceptable; expiry monitoring mandatory |

DNS is orthogonal: `dns.enabled: false` requires Axonwall to publish the
SRV records itself.

## Operator procedures

See `templates/NOTES.txt` (printed on install): role handover before
retiring the CA/CRL master, `ipa server-del` before uninstall, restore
same-host/same-version forcing re-init of other masters, upgrade =
stateful migration (same OS major in-place; cross-major = add replicas,
retire old).

## Image pin

`quay.io/freeipa/freeipa-server:almalinux-10-4.13.4@sha256:b2428a767e13e1faea3c8159defdcbfad47773666f36529c644dcf2ab1ed1cff`
— digest verified against the quay.io registry API 2026-12-12 (the
floating `almalinux-10` tag served the identical digest that day).
Mirror + bump procedure: [../../docs/image-mirroring.md](../../docs/image-mirroring.md).
