#!/usr/bin/env python3
"""Scheduled mirror sync: keep ghcr.io/axonwall/* serving the pinned digests.

Reads mirror/images.json. For each image:
  1. Resolve the upstream versioned tag. If it no longer serves the pinned
     digest, upstream mutated the tag (this happened 2026-12-15: the
     almalinux-10-4.13.4 tag was re-pushed and the old pinned digest went
     404 on quay.io). That is reported as drift and fails the run -- the
     mirror keeps serving the pinned bytes, and re-pinning is a reviewed PR,
     never a silent scheduled overwrite.
  2. Inspect the mirror (authenticated). If it does not serve the pinned
     digest, copy by digest with skopeo --all (digest-preserving) and verify.

Credentials come from the environment (GHCR_USER / GHCR_TOKEN in CI, the
least-privilege GITHUB_TOKEN with packages: write). No credentials are read
from files.
"""

import json
import os
import subprocess
import sys
import urllib.request
from pathlib import Path

ACCEPT = ", ".join(
    [
        "application/vnd.oci.image.index.v1+json",
        "application/vnd.docker.distribution.manifest.list.v2+json",
        "application/vnd.oci.image.manifest.v1+json",
        "application/vnd.docker.distribution.manifest.v2+json",
    ]
)


def anonymous_token(registry: str, repo: str):
    if registry == "quay.io":
        url = f"https://quay.io/v2/auth?service=quay.io&scope=repository:{repo}:pull"
    elif registry == "ghcr.io":
        url = f"https://ghcr.io/token?service=ghcr.io&scope=repository:{repo}:pull"
    else:
        return None
    with urllib.request.urlopen(url, timeout=30) as resp:
        return json.load(resp).get("token")


def served_digest(repository: str, ref: str) -> str:
    registry, _, repo = repository.partition("/")
    req = urllib.request.Request(
        f"https://{registry}/v2/{repo}/manifests/{ref}",
        headers={"Accept": ACCEPT},
        method="HEAD",
    )
    token = anonymous_token(registry, repo)
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=30) as resp:
        return resp.headers["Docker-Content-Digest"]


def mirror_digest(mirror: str, tag: str, creds: str):
    """Digest the mirror serves for tag, or None if absent/unreadable."""
    out = subprocess.run(
        ["skopeo", "inspect", "--creds", creds, f"docker://{mirror}:{tag}"],
        capture_output=True,
        text=True,
    )
    if out.returncode != 0:
        return None
    return json.loads(out.stdout)["Digest"]


def main() -> int:
    user = os.environ.get("GHCR_USER", "")
    token = os.environ.get("GHCR_TOKEN", "")
    if not user or not token:
        print("::error::GHCR_USER/GHCR_TOKEN must be set", file=sys.stderr)
        return 1
    creds = f"{user}:{token}"
    images = json.loads(Path("mirror/images.json").read_text())["images"]
    fail = 0
    for img in images:
        src, tag = img["source_repository"], img["tag"]
        digest, dst = img["digest"], img["mirror_repository"]
        print(f"=== {src}:{tag}@{digest} -> {dst}:{tag}")
        try:
            upstream = served_digest(src, tag)
        except Exception as exc:  # noqa: BLE001 - report and fail closed
            print(f"::error::{src}:{tag}: could not resolve upstream: {exc}")
            fail = 1
            upstream = None
        if upstream is not None and upstream != digest:
            print(
                f"::error::{src}:{tag} now serves {upstream}, pinned {digest} "
                "-- upstream tag mutated; re-pin in a reviewed PR "
                "(chart values + mirror/images.json), mirror left untouched"
            )
            fail = 1
        served = mirror_digest(dst, tag, creds)
        if served == digest:
            print(f"mirror already serves {digest}; nothing to copy")
            continue
        print(f"mirror serves {served!r}; copying by digest")
        subprocess.run(
            [
                "skopeo", "copy", "--all",
                f"docker://{src}@{digest}",
                f"docker://{dst}:{tag}",
                "--dest-creds", creds,
            ],
            check=True,
        )
        served = mirror_digest(dst, tag, creds)
        print(f"mirror serves {served} (expected {digest})")
        if served != digest:
            print(f"::error::{dst}:{tag} serves {served}, expected {digest}")
            fail = 1
    return fail


if __name__ == "__main__":
    sys.exit(main())
