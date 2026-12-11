#!/usr/bin/env bash
set -euo pipefail

# On GitHub, repeat the errors of a failed build as an annotation, which can be
# read without signing in.
if [ -n "${GITHUB_ACTIONS:-}" ] && [ -z "${BUILD_LOGGED:-}" ]; then
  log=$(mktemp)
  set +e
  BUILD_LOGGED=1 "$0" "$@" 2>&1 | tee "$log"
  rc=${PIPESTATUS[0]}
  set -e
  if [ "$rc" -ne 0 ]; then
    summary=$({
      grep -E -A2 'error:|Error:|\*\*\*|^FAILED|Undefined symbols|^ld: ' "$log" | head -n 60
      echo '--- last lines ---'
      tail -n 25 "$log"
    } | cut -c1-300 | sed -e 's/%/%25/g' | awk '{printf "%s%%0A", $0}')
    echo "::error title=Build log::$summary"
  fi
  exit "$rc"
fi

qucs_src=$(cd "$1" && pwd)
qucsator_src=$(cd "$2" && pwd)
prefix=$3
cmake_prefix=$prefix
if command -v cygpath >/dev/null; then cmake_prefix=$(cygpath -m "$prefix"); fi
destdir=${4:-}
work=$PWD/_work
jobs=$(getconf _NPROCESSORS_ONLN 2>/dev/null || sysctl -n hw.ncpu)
mkdir -p "$work"

if ! command -v admsXml >/dev/null; then
  echo "::group::ADMS"
  curl -fsSL "https://github.com/Qucs/ADMS/releases/download/release-${ADMS_VERSION:-2.3.7}/adms-${ADMS_VERSION:-2.3.7}.tar.gz" | tar xz -C "$work"
  (cd "$work"/adms-* && ./configure --prefix="$work/tools" CFLAGS="-O2 -std=gnu17" && make -j"$jobs" && make install)
  export PATH="$work/tools/bin:$PATH"
  echo "::endgroup::"
fi

echo "::group::qucsator"
cd "$qucsator_src"
perl -pi -e 's/\bnew open \(\)/new class open ()/' src/spsolver.cpp
./bootstrap
./configure --prefix="$prefix" --disable-doc ${QUCSATOR_CONFIGURE_ARGS:-}
make -j"$jobs" || make
make install DESTDIR="$destdir"
echo "::endgroup::"

echo "::group::qucs"
extra=()
while IFS= read -r arg; do
  if [ -n "$arg" ]; then extra+=("$arg"); fi
done <<< "${QUCS_CMAKE_ARGS:-}"
cmake -S "$qucs_src" -B "$work/qucs-build" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$cmake_prefix" \
  ${extra[@]+"${extra[@]}"}
if [ -f "$qucs_src/VERSION" ]; then mv "$qucs_src/VERSION" "$qucs_src/VERSION.txt"; fi
cmake --build "$work/qucs-build" --parallel "$jobs"
DESTDIR="$destdir" cmake --install "$work/qucs-build"
echo "::endgroup::"
