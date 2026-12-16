# Running the ASAP7 baseline

This block uses the [ORFS tutorial](https://openroad-flow-scripts.readthedocs.io/en/latest/tutorials/FlowTutorial.html) with the Matrix top and the bundled ASAP7 platform. Run these commands in Ubuntu from the repository root. The example assumes the two checkouts are siblings and the tools are on PATH.

```bash
# Keep generated files in this checkout's ignored build directory.
ORFS="$HOME/projects/silicon/OpenROAD-flow-scripts/flow"
PROJECT="$PWD"
export YOSYS_EXE="$(command -v yosys)"
export OPENROAD_EXE="$(command -v openroad)"
export OPENSTA_EXE="$(command -v sta)"
run_matrix() {
    make -C "$ORFS" DESIGN_CONFIG="$PROJECT/flow/config.mk" \
        WORK_HOME="$PROJECT/build" NUM_CORES=4 "$@"
}

# Run synthesis through GDS merge, then check the merged geometry.
run_matrix all
run_matrix drc
```

For a walkthrough, substitute individual targets in order for `all`. Use `run_matrix gui_final` after finishing to inspect the layout in an environment with a display.

| Target | What to inspect |
| --- | --- |
| synth | Check the mapped cell types, area and warnings in the synthesis reports. |
| floorplan | Check the square core, rows and power grid in 2_floorplan.odb. |
| place | Look for dense regions near the arithmetic and boundary pins. |
| cts | Compare setup and hold slack after clock buffers are inserted. |
| route | Review congestion, antenna checks and detailed routing errors. |
| finish | Read 6_report.log for extracted timing and inspect 6_final.gds in KLayout. |
| drc | Check the KLayout report for geometry violations independently of router errors. |

Look under `build/{logs,reports,results}/asap7/Matrix/base/`. For later experiments, give each run a new name, e.g. `run_matrix FLOW_VARIANT=util40 CORE_UTILIZATION=40 all`. Use the same variant and settings for its DRC run.

The clock and interface budgets in [constraint.sdc](constraint.sdc) are assumptions for a standalone block. Each PE registers its result every cycle, so the seven-cycle operation still needs single-cycle arithmetic timing. The slow library corner (WC, 0.63 V, 100 °C) stresses setup. Hold at this corner alone cannot establish fast-corner hold closure. The bundled ASAP7 platform provides no LVS deck. This exercise covers a predictive technology and does not establish fabrication readiness.

## Checking the mapped logic

After synthesis, use the installed ASAP7 behavioral models with Icarus Verilog. This is a functional simulation without routed delays. The TT models here supply logic functions. Static timing uses the WC Liberty files.

```bash
# Run from the repository root with ORFS set as above.
for tb in matrix_tb matrix_tb_custom; do
    iverilog -g2012 -s "$tb" -o "build/gate_$tb.vvp" \
        build/results/asap7/Matrix/base/1_2_yosys.v \
        "$ORFS"/platforms/asap7/verilog/stdcell/asap7*.v \
        "testbenches/$tb.v" && vvp "build/gate_$tb.vvp"
done
```

Read both summaries for mismatches. The sample bench should pass all matrices and the extended bench should pass all 31 tests, including 160 random operations.

## Compatibility note

The installed OpenROAD build returns the default timing scene as a plain string. The original run stopped while drawing a clock tree after extraction. The [final report hook](scene_name.tcl) handles that string for the ORFS image script. The run resumed at `do-6_report`, then completed `finish`. The hook is now enabled in config.mk for fresh runs. The GUI reported empty congestion and IR drop heat maps, so use the numerical reports for those checks.

To repeat the final functional check, substitute `6_final.v` for `1_2_yosys.v` in the simulation command above. Both benches also passed on this final netlist without delay annotation.

## KLayout on memory-limited WSL

The standard `run_matrix drc` target uses hierarchical processing. On this 7.7 GiB WSL instance the latch-up check reached roughly 4.9 GB of resident memory and was stopped. To reproduce the lower-memory run, use the following commands **instead of** the DRC target after `run_matrix all`. Only the processing mode in a temporary deck copy changes. The original rule definitions and GDS remain intact.

```bash
# Support the CRLF line endings in the bundled XML deck.
sed 's/^deep\r*$/flat/' "$ORFS/platforms/asap7/drc/asap7.lydrc" > build/asap7-flat.lydrc

# Check the same merged layout and write a separate marker database.
klayout -zz -rd in_gds="$PROJECT/build/results/asap7/Matrix/base/6_final.gds" \
    -rd report_file="$PROJECT/build/flat.lyrdb" -r "$PROJECT/build/asap7-flat.lydrc" \
    >build/flat.log 2>&1
```

Open the GDS and load `build/flat.lyrdb` in the KLayout Marker Browser. A successful process exit only means the checks ran. Inspect the items in the database to judge the result.

## Optional timing cross-check

After `all`, run from the project root with the ORFS variable defined above. This reads the final database, constraints and extracted parasitics without changing them. The library filenames match the ORFS revision in the [baseline](../baseline/README.md).

```bash
# Reproduce the slow corner first, then check fast cells on the same wires.
for corner in SS FF; do
    ORFS="$ORFS" PVT="$corner" openroad -threads 2 -exit flow/check_timing.tcl \
        > "build/$corner.log" 2>&1 || break
    tail -n 4 "build/$corner.log"
done
```

Inspect the full logs for the paths and warnings. The SIMPLE library emits STA-1212 warnings about timing groups from output ports. The slow-corner results match the ORFS final report.
