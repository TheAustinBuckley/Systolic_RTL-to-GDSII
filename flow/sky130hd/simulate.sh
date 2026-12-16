#!/usr/bin/env bash
# Run both existing benches from the checkout root. No delay annotation.
set -euo pipefail
cd "$(dirname "$0")/../.."
models=${SKY130_MODELS:-../oss-cad-suite/examples/eqy/spm}
results=build/results/sky130hd/Matrix/base
mkdir -p build/sky130hd-sim

# An optional argument selects a single milestone for incremental checks.
stages=(rtl 1_2_yosys 6_final)
if (( $# )); then stages=("$@"); fi
for stage in "${stages[@]}"; do
    case "$stage" in
        rtl) sources=(design/*.v) ;;
        1_2_yosys|6_final)
            # Comment the stray label after an endif in the EQY bleeder model.
            # Preserve the installed models. UNIT_DELAY is empty for functional simulation.
            cells=build/sky130hd-sim/cells.v
            sed 's/^`endif SKY130_FD_SC_HD__LPFLOW_BLEEDER_FUNCTIONAL_V$/`endif \/\/ SKY130_FD_SC_HD__LPFLOW_BLEEDER_FUNCTIONAL_V/' "$models/sky130_fd_sc_hd.v" > "$cells"
            sources=(-DFUNCTIONAL -DUNIT_DELAY= "$models/primitives.v" "$cells" "$results/$stage.v") ;;
        *) echo "Unknown stage $stage" >&2; exit 2 ;;
    esac
    for tb in matrix_tb matrix_tb_custom; do
        out="build/sky130hd-sim/${stage}_$tb"
        iverilog -g2012 -s "$tb" -o "$out.vvp" "${sources[@]}" "testbenches/$tb.v"
        vvp "$out.vvp" > "$out.log"
        # Both benches can exit normally on a mismatch. Require the success text.
        pass='All matrix results passed.'
        if [[ "$tb" == matrix_tb_custom ]]; then pass='ALL 31 TESTS PASSED'; fi
        grep -Fq "$pass" "$out.log" || { tail -n 12 "$out.log"; exit 1; }
        echo "$stage $tb   $pass"
    done
done
