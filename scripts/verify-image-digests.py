#!/usr/bin/env python3
"""Verify each chart's pinned image digest resolves in its registry.

Reads image.repository/tag/digest from every charts/*/values.yaml (simple
indentation-aware scan; values files here keep image: at top level), then
fetches the manifest by tag using the anonymous token flow (quay.io and
ghcr.io) and compares Docker-Content-Digest with the pin.

A chart with an empty digest is reported as a warning only if its values
carry a spike-gated TODO marker; otherwise it is an error, per
docs/chart-conventions.md (pin by tag AND digest).
"""

import json
import re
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


def read_image_pin(values_path: Path) -> dict:
    pin, in_image = {}, False
    for line in values_path.read_text().splitlines():
        if re.match(r"^image:\s*$", line):
            in_image = True
            continue
        if in_image:
            if line and not line.startswith((" ", "\t", "#")):
                break
            m = re.match(r"^\s+(repository|tag|digest):\s*\"?([^\"#\s]+)\"?", line)
            if m:
                pin[m.group(1)] = m.group(2)
    return pin


def anonymous_token(registry: str, repo: str) -> str | None:
    if registry == "quay.io":
        url = f"https://quay.io/v2/auth?service=quay.io&scope=repository:{repo}:pull"
    elif registry == "ghcr.io":
        url = f"https://ghcr.io/token?service=ghcr.io&scope=repository:{repo}:pull"
    else:
        return None
    with urllib.request.urlopen(url, timeout=30) as resp:
        return json.load(resp).get("token")


def served_digest(repository: str, tag: str) -> str:
    registry, _, repo = repository.partition("/")
    req = urllib.request.Request(
        f"https://{registry}/v2/{repo}/manifests/{tag}",
        headers={"Accept": ACCEPT},
        method="HEAD",
    )
    token = anonymous_token(registry, repo)
    if token:
        req.add_header("Authorization", f"Bearer {token}")
    with urllib.request.urlopen(req, timeout=30) as resp:
        return resp.headers["Docker-Content-Digest"]


def main() -> int:
    fail = 0
    for values in sorted(Path("charts").glob("*/values.yaml")):
        chart = values.parent.name
        pin = read_image_pin(values)
        repo, tag, digest = pin.get("repository"), pin.get("tag"), pin.get("digest", "")
        if not repo or not tag:
            print(f"::error::{chart}: image.repository/tag missing in values.yaml")
            fail = 1
            continue
        if not digest:
            if "spike-gated" in values.read_text():
                print(f"::warning::{chart}: digest unpinned (spike-gated TODO) for {repo}:{tag}")
                continue
            print(f"::error::{chart}: image.digest is empty; pin by tag AND digest")
            fail = 1
            continue
        try:
            served = served_digest(repo, tag)
        except Exception as exc:  # noqa: BLE001 - report and fail closed
            print(f"::error::{chart}: could not fetch {repo}:{tag}: {exc}")
            fail = 1
            continue
        if served != digest:
            print(f"::error::{chart}: {repo}:{tag} serves {served}, pinned {digest}")
            fail = 1
        else:
            print(f"{chart}: {repo}:{tag}@{digest} verified")
    return fail


if __name__ == "__main__":
    sys.exit(main())
