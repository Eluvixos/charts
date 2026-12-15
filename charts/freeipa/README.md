# freeipa chart

FreeIPA server for Axonwall's enterprise k3s tier: directory (389 DS),
Kerberos, integrated BIND DNS (optional), Dogtag CA (mode-selectable).
Own-written chart around the official FreeIPA server image
(upstream `quay.io/freeipa/freeipa-server`, mirrored to
`ghcr.io/axonwall/freeipa-server`, which is the default repository),
pinned by versioned tag + digest. Chart version 0.1.3,
`appVersion` 4.13.4, `kubeVersion: >=1.28.0-0`.

> **Spike-gated / unverified — not production-proven.** Runtime behaviour
> under `hostUsers: false` on Axonwall's k3s v1.32.3 is **not proven**
> until the D18 hardware spike reads out. The user-namespace gate
> (`UserNamespacesSupport`) is only default-on from Kubernetes 1.33, so
> on 1.32.3 it must be enabled explicitly and the bundled
> containerd/runc must prove writable cgroups and idmapped PVC mounts;
> UDP 88/464 exposure, the exact capability set, install-options file
> mechanics, replica-join argv, and backup-from-shared-`/data` are
> likewise unproven. AlmaLinux 10 also requires x86-64-v3 on x86_64 and
> arm64 image availability is unverified. CI proves rendering and
> fail-closed validation only. If the spike fails outright, FreeIPA
> waits — no privileged/hostNetwork workaround will be bent into this
> chart.

## Shape

- **One Helm release per FreeIPA server**, `mode: master|replica`.
  Replication is FreeIPA multi-master (bilateral LDAP + Dogtag
  agreements), never `replicas: N`. Super mode = 3 replicas, ≥2 with CA;
  2 replicas is explicitly degraded (CA SPOF) and must be labelled as
  such. See "Replica / HA" below.
- StatefulSet (fixed 1 replica, `OnDelete` updates — image bumps are
  stateful migrations), a headless Service plus a client Service
  (`service.type`, default `ClusterIP`), one RWO PVC (≥20Gi enforced,
  default storage class `axonwall-zfs-local`) at `/data`.
- Scheduling spread across nodes is **soft by default**
  (`affinity.antiAffinity: preferred`,
  `topologySpread.whenUnsatisfiable: ScheduleAnyway`) so a single-node
  or degraded 2-node cluster still schedules. For the 3-node super-mode
  definition, harden both (`required` / `DoNotSchedule`) — the chart
  does not enforce node separation out of the box.
- `hostUsers: false`; **no privileged, no hostNetwork/hostPID/hostIPC**.
  `SYS_ADMIN` capability inside the user namespace for systemd, all other
  capabilities dropped (spike-gated, tighten if the spike allows).
- Exposed ports: 53 TCP+UDP (only when `dns.enabled`), 80, 443, 389,
  636, 88 TCP+UDP, 464 TCP+UDP. Dogtag internal ports (7389/8443/9443)
  are never declared or exposed.
- Uninstall/disable **retains the PVC**
  (`helm.sh/resource-policy: keep` + StatefulSet PVC retention policy).
  Secrets are operator-supplied references, never chart-managed, so the
  chart neither creates nor deletes them. Identity data deletion is a
  separate explicit operator action.
- Probes: startup probe tolerates slow Dogtag install (~15 min);
  readiness checks TCP 389/88/443 plus an anonymous root-DSE
  `ldapsearch` (not an authenticated bind); liveness is LDAP TCP.

## Values contract (monorepo interface)

The Axonwall monorepo emits `HelmChart` CR values against exactly these
keys; renaming one is a breaking chart change. Every value in
`values.yaml` is listed with its default; `""` means the default is
empty and rendering fails closed until a value is supplied where the
meaning column says required.

| Key | Default | Meaning |
|---|---|---|
| `mode` | `master` | `master` (first server) \| `replica` (join existing realm) |
| `realm` | `""` (required) | Permanent Kerberos realm, uppercase, never `.LOCAL` |
| `domain` | `""` (required) | Permanent DNS domain, real subdomain or `home.arpa`, never `.local` |
| `fqdn` | `""` (required) | This server's permanent FQDN, must be under `domain` |
| `image.repository` | `ghcr.io/axonwall/freeipa-server` | Public mirror of upstream `quay.io/freeipa/freeipa-server` (first sync + anonymous pull verified 2026-12-15); digest pin makes bytes identical either way |
| `image.tag` | `almalinux-10-4.13.4` | Versioned tag; floating tags forbidden |
| `image.digest` | `sha256:7d0e5cb6a892bae474f3918084d0fc1da1d7097041e9747a3421608c9bc20db1` | Manifest digest, verified vs quay.io + mirror 2026-12-15, CI re-verifies |
| `image.pullPolicy` | `IfNotPresent` | `Always` \| `IfNotPresent` \| `Never` |
| `image.pullSecrets` | `[]` | Image pull secret names |
| `secrets.dm.name` | `""` (required) | Secret ref: Directory Manager password |
| `secrets.dm.key` | `password` | Key within the DM Secret |
| `secrets.admin.name` | `""` (required) | Secret ref: admin password (must differ from DM) |
| `secrets.admin.key` | `password` | Key within the admin Secret |
| `replica.masterFqdn` | `""` (replica: required) | Existing server to join from |
| `replica.otpSecretRef.name` | `""` (replica: required) | Secret ref: one-time join password |
| `replica.otpSecretRef.key` | `otp` | Key within the OTP Secret |
| `replica.setupCa` | `true` | Install Dogtag CA replica on this server |
| `dns.enabled` | `true` | Integrated BIND authoritative for the identity zone only |
| `dns.forwarders` | `[]` | BIND forwarders; empty = none (`--no-forwarders`) |
| `ca.mode` | `integrated` | `integrated` \| `external` \| `ca-less` (first server only; non-`integrated` on `mode: replica` fails the render — see CA modes) |
| `ca.external.signer` | `""` (external: required) | Signing CA name; `mkcert` refused (see below). Must be empty on a replica |
| `ca.external.chainSecretName` | `""` (external: required) | Secret: `ipa-ca.crt`, `ca-chain.crt`. Must be empty on a replica |
| `ca.caLess.leafSecretName` | `""` (ca-less: required) | Secret: `http.crt/.key`, `ldap.crt/.key`, `ca.crt`. Must be empty on a replica |
| `persistence.size` | `20Gi` | ≥20Gi enforced (`Gi`/`Ti` only) |
| `persistence.storageClass` | `axonwall-zfs-local` | Storage class; `""` = cluster default class |
| `persistence.accessMode` | `ReadWriteOnce` | `ReadWriteOnce` \| `ReadWriteMany` |
| `resources.requests.cpu` | `"2"` | CPU request (Dogtag install floor) |
| `resources.requests.memory` | `4Gi` | Memory request (installs fail below ~4GiB) |
| `resources.limits.cpu` | `"4"` | CPU limit |
| `resources.limits.memory` | `8Gi` | Memory limit |
| `affinity.antiAffinity` | `preferred` | `preferred` \| `required` \| `none` (soft by default; see Shape) |
| `topologySpread.enabled` | `true` | Emit topology spread constraint across hostnames |
| `topologySpread.maxSkew` | `1` | Max skew for the spread constraint |
| `topologySpread.whenUnsatisfiable` | `ScheduleAnyway` | `ScheduleAnyway` \| `DoNotSchedule` |
| `service.type` | `ClusterIP` | Client Service type: `ClusterIP` \| `NodePort` \| `LoadBalancer` |
| `service.annotations` | `{}` | Annotations on the client Service |
| `networkPolicy.enabled` | `false` | Ingress NetworkPolicy (namespace-internal replica traffic only; host-consumer ingress deliberately not guessed) |
| `backup.enabled` | `false` | ipa-backup CronJob (see Backup) |
| `backup.schedule` | `17 3 * * *` | Cron schedule |
| `backup.destination` | `""` (enabled: required) | Operator upload **base URL**; the archive is PUT to `<destination>/ipa-backup-<timestamp>.tar.enc` |
| `backup.encryptionKeySecretRef.name` | `""` (enabled: required) | Secret ref: archive encryption passphrase |
| `backup.encryptionKeySecretRef.key` | `passphrase` | Key within the encryption Secret |
| `backup.retention` | `7` | Local archives kept on the PVC before pruning |
| `commonLabels` | `{}` | Extra labels on all resources |
| `commonAnnotations` | `{}` | Extra annotations on all resources |
| `nodeSelector` | `{}` | Pod node selector |
| `tolerations` | `[]` | Pod tolerations |

### Fail-closed secrets and validation

Secrets are **references only** (Secret name + key). No default
credentials exist anywhere in this chart; the DM and admin passwords
must be separate credentials (the single-env-password shortcut that
sets both is not supported). Passwords/OTP reach the pod only as Secret
env vars in the init container, which writes the install-options file
on the PVC for first install; that file is removed on the next start
once FreeIPA is installed, so credentials do not persist in plaintext
on the PVC beyond the install window. They never appear in values or
rendered manifests.

Rendering fails closed (each rule has a negative CI case under `ci/`)
when: `realm`/`domain`/`fqdn` are missing, `realm` is not uppercase,
`domain`/`realm` end in `.local`/`.LOCAL`, `fqdn` is not under
`domain`, either secret reference is missing, DM and admin references
are the same name+key, replica mode lacks `replica.masterFqdn` or the
OTP reference, a replica sets a non-integrated `ca.mode` or any
`ca.external.*`/`ca.caLess.*` field, external CA mode lacks
signer/chain or names `mkcert` as signer, ca-less mode lacks the
leaf Secret, backup is enabled without destination or
encryption-key reference, or `persistence.size` is under 20Gi.

## CA modes (D10 matrix)

DNS and CA scope are operator-optional with fail-closed validation;
the defaults are integrated BIND (identity zones only) + integrated
Dogtag. Kerberos and the web UI cannot be disabled — there is no
LDAP-only FreeIPA.

| Mode | Who signs | Renewal | Position |
|---|---|---|---|
| `integrated` (default) | Dogtag self-signed root | certmonger + CA renewal master | Default; ≥2 CA replicas in HA |
| `external` | Operator's real CA signs IPA CSR into a sub-CA cert (`CA:true`) | Operator CSR round-trip; IPA CA cert cannot auto-renew | Corporate-PKI chaining. **mkcert cannot do this** (leaf-only issuance, root pathlen 0) — `ca.external.signer: mkcert` is refused at render with an explanation |
| `ca-less` | Operator-supplied leaf certs | Operator, untracked by certmonger | Lab/small only; mkcert-minted leaves acceptable; expiry monitoring mandatory |

`ca.mode` is consumed by the **first server's** (`mode: master`)
install options only. A replica's CA behaviour is governed by
`replica.setupCa` only, and the chart fails closed on the illegal
combination: a non-integrated `ca.mode` on a `mode: replica`
release — or any stray `ca.external.*` / `ca.caLess.*` field there —
fails the render instead of silently mounting a Secret nothing
reads. There is nothing for `external` to wire on a replica (the
Dogtag CA, including an external-CA-signed IPA CA, replicates from
the master via `replica.setupCa`), and a ca-less replica would need
per-replica leaf certificates, which this chart does not provide
(the single shared leaf Secret would be the master's certificates).
Set `ca.mode` on the first server only; on replicas, remove
`ca.mode`/`ca.external`/`ca.caLess` and use `replica.setupCa`.

DNS is orthogonal: with `dns.enabled: true` the integrated BIND is
authoritative for the identity zone only (with `--auto-reverse`) and
clients never point at it directly — Unbound forwards. With
`dns.enabled: false`, Axonwall must publish the
`_ldap`/`_kerberos`/`_kpasswd`/`ipa-ca` SRV records itself (host BIND
record declarations) or clients cannot discover the server.

## Replica / HA

HA is additional releases with `mode: replica`, each with its own
permanent FQDN and RWO PVC, joining from `replica.masterFqdn` with a
one-time password supplied by Secret reference
(`replica.otpSecretRef`); the OTP never appears in values, rendered
manifests, or logs. Keep `replica.setupCa: true` on at least two
replicas: super mode is 3 replicas with ≥2 CA replicas, because the
first master holds the CA-renewal and CRL-publisher roles and losing
the only CA replica loses renewal/CRL. Two replicas is degraded HA
(CA single point of failure) and must be labelled as such. Scheduling
spread is soft by default (see Shape) — harden
`affinity.antiAffinity`/`topologySpread.whenUnsatisfiable` for a real
3-node deployment. Role handover before retiring the CA/CRL master
and `ipa server-del` before uninstall are operator procedures (see
`templates/NOTES.txt`), never chart automation.

## Backup

`backup.enabled: true` adds a CronJob (default schedule
`17 3 * * *`) that runs online data-only `ipa-backup --data` from a
pod sharing the server's `/data` PVC (pinned to the server's node,
since the PVC is RWO), encrypts the archive with
`openssl enc -aes-256-cbc -pbkdf2` using the passphrase from
`backup.encryptionKeySecretRef`, and PUTs it to
`<backup.destination>/ipa-backup-<timestamp>.tar.enc`. Destination and
key custody are operator-supplied — there is no default destination,
and enabling backup without both fails the render. `backup.retention`
local archives are kept on the PVC before pruning. Whether
`ipa-backup --data` works from a side pod sharing `/data` (vs exec
into the server pod) is spike-gated/unverified. Full `ipa-backup` is
offline-only; `ipa-restore` is same-hostname/same-version only and
forces re-initialisation of the other masters — restore is a
rehearsed operator procedure, never chart automation.

## Operator procedures

See `templates/NOTES.txt` (printed on install): role handover before
retiring the CA/CRL master, `ipa server-del` before uninstall, restore
same-host/same-version forcing re-init of other masters, upgrade =
stateful migration (same OS major in-place; cross-major = add replicas,
retire old).

## Image pin

`ghcr.io/axonwall/freeipa-server:almalinux-10-4.13.4@sha256:7d0e5cb6a892bae474f3918084d0fc1da1d7097041e9747a3421608c9bc20db1`
— digest verified against the quay.io registry API 2026-12-15 and
served identically by the public mirror (anonymous pull verified
2026-12-15); re-verified by CI on every PR. Upstream re-pushed the
mutable tag after the 2026-12-12 pin and the previous digest went 404
on quay.io, which is exactly the failure mirroring exists to prevent.
Mirror + bump procedure:
[../../docs/image-mirroring.md](../../docs/image-mirroring.md).
