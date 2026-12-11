#!/usr/bin/env bash
set -euo pipefail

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
# On case-insensitive filesystems VERSION shadows the C++ <version> header.
if [ -f VERSION ]; then mv VERSION VERSION.txt; fi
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
