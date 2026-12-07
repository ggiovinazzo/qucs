#!/usr/bin/env bash
set -uo pipefail

qucs=$1
qucsator=$2
src=$3
work=$(mktemp -d)

required=(
  tests/TR_resistor.prj/resistor.sch
  tests/AC_bandpass.prj/bandpass.sch
  tests/DC_AC_SP_stab.prj/stab.sch
)
advisory=(
  tests/DC_SW_diode.prj/diode.sch
)

simulate() {
  local sch=$1 name net dat
  name=$(basename "$sch" .sch)
  net="$work/$name.net"
  dat="$work/$name.dat"
  "$qucs" -n -i "$src/$sch" -o "$net" >"$work/$name.qucs.log" 2>&1 || return 1
  "$qucsator" -i "$net" -o "$dat" >"$work/$name.sim.log" 2>&1 || { cat "$net" "$work/$name.sim.log"; return 1; }
  grep -q '<indep ' "$dat" && grep -q '<dep ' "$dat" || { cat "$net" "$work/$name.sim.log"; return 1; }
  echo "$(grep -c '<dep ' "$dat") dependent vectors"
}

failed=0
for sch in "${required[@]}"; do
  if out=$(simulate "$sch"); then
    echo "PASS $sch: $out"
  else
    echo "FAIL $sch"
    echo "$out"
    echo "::error::Simulation failed: $sch"
    failed=1
  fi
done
for sch in "${advisory[@]}"; do
  if out=$(simulate "$sch"); then
    echo "PASS $sch: $out"
  else
    echo "WARN $sch"
    echo "$out"
    echo "::warning::Simulation failed (non-blocking): $sch"
  fi
done

rm -rf "$work"
exit $failed
