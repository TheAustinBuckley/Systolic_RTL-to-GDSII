#!/usr/bin/env bash
# Reproduce the additional LVS diagnostic after ORFS creates 6_final.cdl.
set -euo pipefail
cd "$(dirname "$0")/../.."
platform="${ORFS:-$HOME/projects/silicon/OpenROAD-flow-scripts/flow}/platforms/sky130hd"
deck="$platform/lvs/sky130hd.lylvs"
results="$PWD/build/results/sky130hd/Matrix/base"
out="$PWD/build/sky-lvs"
mkdir -p "$out"

# The substitutions below apply to this exact bundled version.
echo "1afade11dd24ea4e64d1ffba54fc17a8f110286712ab942928d2f5e021bb3caf  $deck" | sha256sum -c -
python3 flow/sky130hd/lvs_reference.py "$results/6_final.cdl" \
    "$platform/cdl/sky130hd.cdl" "$out/used.cdl"

# Model the p-substrate at physical p-taps, combine symmetric transistor
# branches in two gates, and simplify both sides of the comparison.
# Only the diagnostic copy changes. Keep all device tolerances intact.
sed -e 's/^SUB = polygons(236, 0)$/SUB = polygons(236, 0) + ((TAP - NWELL) \&amp; PSDM)/' \
    -e 's/^netlist.simplify$/netlist.simplify\njoin_symmetric_nets("sky130_fd_sc_hd__a21oi_2")\njoin_symmetric_nets("sky130_fd_sc_hd__a21boi_2")\nnetlist.combine_devices/' \
    -e 's/^#schematic.simplify$/schematic.simplify/' \
    -e 's/report_lvs("lvs_report.lvsdb")/report_lvs("tapcheck.lvsdb")/' \
    "$deck" > "$out/tapcheck.lylvs"

# With no report_file argument, this deck writes an LVS comparison database.
klayout -b -rd in_gds="$results/6_final.gds" -rd cdl_file="$out/used.cdl" \
    -rd target_netlist="$out/tapcheck.cir" -r "$out/tapcheck.lylvs" \
    2>&1 | tee "$out/tapcheck.log"
grep -Fq 'Congratulations! Netlists match.' "$out/tapcheck.log"
