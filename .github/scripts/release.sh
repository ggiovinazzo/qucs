#!/usr/bin/env bash
# Publishes the files in a directory as a GitHub release, with readable notes.
# Needs: TAG, SHA, GH_REPO, QUCSATOR_REPO, QUCSATOR_REF, PRERELEASE.
set -euo pipefail

dist=$(cd "$1" && pwd)

# Give every package the same naming scheme.
rename() {
  local pattern=$1 name=$2 files
  # shellcheck disable=SC2206 # the pattern must expand
  files=("$dist"/$pattern)
  if [ "${#files[@]}" -eq 1 ] && [ -f "${files[0]}" ] && [ "${files[0]}" != "$dist/$name" ]; then
    mv "${files[0]}" "$dist/$name"
  fi
}
rename '*.deb' "qucs-$TAG-linux-x86_64.deb"
rename '*.rpm' "qucs-$TAG-fedora-x86_64.rpm"

assets=()
for f in "$dist"/*; do
  if [ "$(basename "$f")" != SHA256SUMS.txt ]; then assets+=("$(basename "$f")"); fi
done
(cd "$dist" && sha256sum "${assets[@]}" > SHA256SUMS.txt)

short=${SHA:0:8}
if [[ "$TAG" == nightly-* ]]; then
  day=${TAG#nightly-}
  day=${day%%-*}
  title="Qucs nightly ${day:0:4}-${day:4:2}-${day:6:2} ($short)"
  same_kind='startswith("nightly-")'
else
  title="Qucs ${TAG#qucs-}"
  same_kind='startswith("nightly-") | not'
fi

row() {
  local platform=$1 pattern=$2 how=$3 f name
  for f in "$dist"/$pattern; do
    [ -f "$f" ] || continue
    name=$(basename "$f")
    printf '| %s | [%s](https://github.com/%s/releases/download/%s/%s) | %s | %s |\n' \
      "$platform" "$name" "$GH_REPO" "$TAG" "$name" "$(du -h "$f" | cut -f1)" "$how"
  done
}

notes=$(mktemp)
{
  if [[ "$TAG" == nightly-* ]]; then
    printf 'Automatic build of the upstream development branch. It may be unstable.\n\n'
  fi
  printf '## Downloads\n\n| Platform | File | Size | How to run |\n|---|---|---|---|\n'
  row 'Windows 64-bit' '*.zip' 'Unzip and run `bin\qucs.exe`'
  row 'macOS (Apple silicon)' '*.dmg' 'Open it and run `bin/qucs`; not notarized, so clear quarantine first (below)'
  row 'Linux, any distribution' '*.AppImage' '`chmod +x` and run'
  row 'Debian / Ubuntu' '*.deb' '`sudo apt install ./<file>`'
  row 'Fedora' '*.rpm' '`sudo dnf install ./<file>`'
  if compgen -G "$dist/*.dmg" >/dev/null; then
    printf '\nOn macOS, after copying the folder out of the disk image: `xattr -dr com.apple.quarantine <folder>`\n'
  fi
  printf '\nVerify a download with `sha256sum -c SHA256SUMS.txt --ignore-missing`.\n'

  previous=$(gh release list --limit 200 --json tagName,createdAt \
    --jq "[.[] | select(.tagName != \"$TAG\") | select(.tagName | $same_kind)] | sort_by(.createdAt) | reverse | .[0].tagName // \"\"" || true)
  if [ -n "$previous" ]; then
    # A zero-width space stops upstream "@name" and "#123" from notifying or linking.
    changes=$(gh api "repos/$GH_REPO/compare/$previous...$SHA" \
      --jq '.commits | reverse | .[] | "\(.sha[0:8]) \(.commit.message | split("\n")[0])"' || true)
    if [ -n "$changes" ]; then
      printf '\n## Changes since %s\n\n' "$previous"
      printf '%s\n' "$changes" | head -n 40 | sed -E \
        -e 's/@/@\xe2\x80\x8b/g' -e 's/#([0-9])/#\xe2\x80\x8b\1/g' \
        -e "s|^([0-9a-f]{8}) |- [\`\1\`](https://github.com/Qucs/qucs/commit/\1) |"
      total=$(printf '%s\n' "$changes" | wc -l)
      if [ "$total" -gt 40 ]; then printf -- '- and %d more\n' $((total - 40)); fi
    fi
  fi

  printf '\n## Sources\n\n- Qucs: [`%s`](https://github.com/Qucs/qucs/commit/%s)\n' "$short" "$SHA"
  printf -- '- Qucsator: [`%s`](https://github.com/%s/tree/%s)\n' \
    "${QUCSATOR_REF#refs/tags/}" "$QUCSATOR_REPO" "${QUCSATOR_REF#refs/tags/}"
} > "$notes"

if gh release view "$TAG" >/dev/null 2>&1; then
  # Drop files that a new one replaces under another name.
  gh release view "$TAG" --json assets --jq '.assets[].name' | while read -r old; do
    if [ ! -e "$dist/$old" ] && compgen -G "$dist/*.${old##*.}" >/dev/null; then
      gh release delete-asset "$TAG" "$old" --yes
    fi
  done
  gh release upload "$TAG" "$dist"/* --clobber
  gh release edit "$TAG" --title "$title" --notes-file "$notes"
else
  flags=()
  if [ "$PRERELEASE" = "true" ]; then flags+=(--prerelease --latest=false); fi
  gh release create "$TAG" "$dist"/* --target "$SHA" --title "$title" \
    --notes-file "$notes" "${flags[@]}"
fi
