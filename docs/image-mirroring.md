# Image mirroring convention

EluvixOS appliances must not depend on a third-party registry being up,
unchanged, or reachable at install time. Every image a chart here uses is
pinned by digest and is to be mirrored into EluvixOS's own registry
namespace.

**Current status:** the first mirror sync ran 2026-12-15 (Mirror image
workflow run 49650983691): `ghcr.io/eluvixos/freeipa-server:almalinux-10-4.13.4`
serves index digest
`sha256:7d0e5cb6a892bae474f3918084d0fc1da1d7097041e9747a3421608c9bc20db1`,
identical to upstream. Both the mirror package and the
`charts/freeipa` chart package are now **public**: anonymous pull of
the pinned mirror digest (and of chart 0.1.2) was verified 2026-12-15,
so chart 0.1.3's default `image.repository` points at the mirror,
`ghcr.io/eluvixos/freeipa-server`. One historical note:

- Upstream re-pushed the mutable `almalinux-10-4.13.4` tag after the
  2026-12-12 pin; the old digest went 404 on quay.io, which is exactly
  the failure mirroring exists to prevent. The chart re-pinned to the
  currently served digest in 0.1.3. Published chart 0.1.2 still
  defaults to upstream with that dead digest — consumers must pin
  0.1.3+ once it publishes (on merge of the mirror-sync PR).

## Mirror home (default taken)

- Mirror registry: **`ghcr.io/eluvixos/*`** — e.g. the FreeIPA server image
  mirrors to `ghcr.io/eluvixos/freeipa-server`, keeping the upstream image
  name and versioned tag. (Default taken at bootstrap; flip if wrong.)
- Charts publish to `oci://ghcr.io/eluvixos/charts/<name>`; images and
  charts therefore share one registry account and one least-privilege
  `GITHUB_TOKEN` publishing path.
- A chart's default `image.repository` may point at the upstream registry
  until the mirror package is public; because the digest is pinned, the
  bytes are identical either way. The monorepo may override the repository
  to the mirror. Once a mirror is proven **and public**, chart defaults
  should flip to the mirror in a version-bumped PR.
- Mirror packages must be **public**: appliances have no registry
  credentials. A private mirror is verified-but-unusable.

## Pin rules

- Pin = versioned tag **+ digest**: `repository:tag@sha256:<digest>`.
  Record where the digest was verified (registry API / pull) in the PR
  that sets or bumps it. Never invent or copy a digest from documentation.
- If a digest cannot be verified, pin the tag only and flag the digest as
  a spike-gated TODO in values and the PR body. (Not currently the case
  for freeipa: its digest was verified against quay.io at bootstrap.)

## Mirror sync procedure

1. Resolve the upstream versioned tag to its manifest digest via the
   registry API (or `skopeo inspect docker://<repo>:<tag>`).
2. Add the image to `mirror/images.json` (source, tag, digest, mirror)
   in the same PR that pins it in chart values. The **Mirror image**
   workflow (`.github/workflows/mirror-image.yaml`) syncs that manifest
   weekly (Monday 06:17 UTC, default branch only) and on bare
   `workflow_dispatch`, via `scripts/mirror-sync.py`: it copies with
   `skopeo copy --all` (digest-preserving) only when the mirror does not
   already serve the pinned digest, using least-privilege
   `packages: write` via `GITHUB_TOKEN`. It **fails** if an upstream
   versioned tag no longer serves its pinned digest — drift is loud,
   the mirror keeps the pinned bytes, and re-pinning is a reviewed PR,
   never a silent scheduled overwrite. For the first mirror of a new
   pin, `workflow_dispatch` with explicit source/tag/digest/mirror
   inputs copies one ad-hoc image.
3. Verify the mirror serves the **same digest**:
   `skopeo inspect docker://ghcr.io/eluvixos/<name>:<tag>` and compare.
4. Bump the chart's `image.tag`/`image.digest` (and chart `version`) in a
   PR; CI re-verifies the digest resolves before merge.

## Digest verification in CI

`scripts/verify-image-digests.py` runs on every PR: for each chart it reads
`image.repository`/`tag`/`digest` from `values.yaml`, fetches the manifest
from the registry (anonymous token flow for quay.io and ghcr.io), and
fails if the served `Docker-Content-Digest` differs from the pin. This
catches upstream tag mutation and typo'd digests before they ship.

## Signing

Cosign signing/provenance is **deferred** (default taken at bootstrap):
digest pinning + mirror + CI verification is the v1 integrity story.
Revisit when the publish pipeline has run for real; signing would be added
to the publish and mirror workflows without changing chart values.
