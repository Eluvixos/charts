# Image mirroring convention

Axonwall appliances must not depend on a third-party registry being up,
unchanged, or reachable at install time. Every image a chart here uses is
pinned by digest and is to be mirrored into Axonwall's own registry
namespace.

**Current status:** no mirror sync has run yet. The `freeipa` chart's
default `image.repository` still points at upstream
`quay.io/freeipa/freeipa-server` (digest-pinned, so the bytes are the
pinned ones); `ghcr.io/axonwall/freeipa-server` does not exist until the
Mirror image workflow below has run and been verified. This document is
the procedure, not a claim that a mirror is live.

## Mirror home (default taken)

- Mirror registry: **`ghcr.io/axonwall/*`** — e.g. the FreeIPA server image
  mirrors to `ghcr.io/axonwall/freeipa-server`, keeping the upstream image
  name and versioned tag. (Default taken at bootstrap; flip if wrong.)
- Charts publish to `oci://ghcr.io/axonwall/charts/<name>`; images and
  charts therefore share one registry account and one least-privilege
  `GITHUB_TOKEN` publishing path.
- A chart's default `image.repository` may point at the upstream registry
  until the first mirror sync has run; because the digest is pinned, the
  bytes are identical either way. The monorepo may override the repository
  to the mirror. Once a mirror is proven, chart defaults should flip to
  the mirror in a version-bumped PR.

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
2. Run the **Mirror image** workflow (`.github/workflows/mirror-image.yaml`,
   manual `workflow_dispatch`) with the upstream repository, tag, digest,
   and mirror destination. It copies with `skopeo copy --all`, which
   preserves the manifest digest, using least-privilege
   `packages: write` via `GITHUB_TOKEN`.
3. Verify the mirror serves the **same digest**:
   `skopeo inspect docker://ghcr.io/axonwall/<name>:<tag>` and compare.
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
