#!/usr/bin/env bash
# Prints the tag of the newest release if it still needs a macOS package.
# A build that ran and failed is not repeated until this branch changes.
# Needs: GH_REPO, GITHUB_SHA.
set -euo pipefail

tag=$(gh release list --limit 100 --json tagName,createdAt \
  --jq 'sort_by(.createdAt) | reverse | .[0].tagName // ""')
if [ -z "$tag" ]; then
  echo "No releases yet" >&2
  exit 0
fi

if [ -n "$(gh release view "$tag" --json assets --jq '.assets[].name | select(endswith(".dmg"))')" ]; then
  echo "$tag already has a macOS package" >&2
  exit 0
fi

# A job that never got a runner has no steps; a real failure has them.
runs=$(gh api "repos/$GH_REPO/actions/workflows/macos-retry.yml/runs?head_sha=$GITHUB_SHA&per_page=50" \
  --jq '.workflow_runs[].id')
for run in $runs; do
  failed=$(gh api "repos/$GH_REPO/actions/runs/$run/jobs" \
    --jq "[.jobs[] | select(.name == \"macOS $tag / macos\" and .conclusion == \"failure\" and (.steps | length) > 0)] | length")
  if [ "$failed" != "0" ]; then
    echo "The macOS build of $tag already failed with this version of the workflows" >&2
    exit 0
  fi
done

echo "$tag"
