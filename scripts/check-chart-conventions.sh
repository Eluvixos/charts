#!/usr/bin/env bash
# Enforce docs/chart-conventions.md on a PR:
#   - every chart has values.schema.json
#   - if files under charts/<name>/ changed vs the PR base, that chart's
#     version in Chart.yaml must differ from the base version
# Usage: check-chart-conventions.sh <base-sha>
set -euo pipefail

base="${1:?usage: check-chart-conventions.sh <base-sha>}"
fail=0

for chart in charts/*/; do
  chart="${chart%/}"
  name="$(basename "$chart")"
  if [ ! -f "$chart/values.schema.json" ]; then
    echo "::error::$name: values.schema.json is mandatory"
    fail=1
  fi

  if git diff --quiet "$base"...HEAD -- "$chart"; then
    continue
  fi

  new_version="$(awk '/^version:/ {print $2; exit}' "$chart/Chart.yaml")"
  old_version="$(git show "$base:$chart/Chart.yaml" 2>/dev/null \
    | awk '/^version:/ {print $2; exit}' || true)"
  if [ -z "$old_version" ]; then
    echo "$name: new chart at $new_version"
  elif [ "$new_version" = "$old_version" ]; then
    echo "::error::$name: chart files changed but version is still $old_version; bump it (docs/chart-conventions.md)"
    fail=1
  else
    echo "$name: version $old_version -> $new_version"
  fi
done

exit "$fail"
