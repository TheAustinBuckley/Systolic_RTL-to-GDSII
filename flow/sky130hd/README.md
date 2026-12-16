# Running Matrix on SKY130 HD

This run follows the [ORFS tutorial](https://openroad-flow-scripts.readthedocs.io/en/latest/tutorials/FlowTutorial.html) using the same top-level Matrix design and both original benches. The [ASAP7 configuration](../README.md) stays at its original path. ORFS separates the two platforms under the ignored build directory.

## Constraints

[config.mk](config.mk) keeps the original 35% target utilization, square core and 0.50 placement density. A 10 µm margin leaves room around the core. The bundled HD Liberty file models typical cells at 1.80 V and 25 °C. There is only one HD timing corner in this checkout.

[constraint.sdc](constraint.sdc) uses nanoseconds and picofarads. The 50 ns period targets 20 MHz. The 5 ns maximum input and output budgets each consume 10% of one period, as in the ASAP7 baseline. Uncertainty, minimum delays and input transition also scale with the period. Both runs assume a 5 fF output load. The seven-cycle operation still updates accumulators on every compute edge.

## Run in WSL2 Ubuntu

Start at the repository root with the ORFS checkout beside it. The baseline uses ORFS commit `6101364b2d7909dd797e1e3e7f80695401cfa4e4`. The [shared scene hook](../scene_name.tcl) handles the OpenROAD default scene when drawing the clock tree.

```bash
# Select the locally installed tools and keep all products outside ORFS.
ORFS="$HOME/projects/silicon/OpenROAD-flow-scripts/flow"
PROJECT="$PWD"
export YOSYS_EXE="$(command -v yosys)"
export OPENROAD_EXE="$(command -v openroad)"
export OPENSTA_EXE="$(command -v sta)"
run_sky130hd() {
    make -C "$ORFS" DESIGN_CONFIG="$PROJECT/flow/sky130hd/config.mk" \
        WORK_HOME="$PROJECT/build" NUM_CORES=4 "$@"
}

# Run the full implementation and inspect both independent checks.
run_sky130hd all
run_sky130hd drc
run_sky130hd lvs
```

For a stage-by-stage replay, use `synth`, `floorplan`, `place`, `cts`, `route` and `finish` in order in place of `all`. Use `run_sky130hd gui_final` to inspect the result. Use a new FLOW_VARIANT for experiments.

Under `build/{logs,reports,results}/sky130hd/Matrix/base/`, inspect the final timing report, the 6_drc.lyrdb marker database and the explicit comparison message in 6_lvs.log. The bundled deck enables back-end and off-grid checks and disables front-end checks. The LVS script can print a mismatch even if make exits successfully.

## Functional checks

The [simulation script](simulate.sh) uses Icarus Verilog and the SkyWater models from the OSS CAD Suite EQY example. Set SKY130_MODELS to a folder containing primitives.v and sky130_fd_sc_hd.v if the example is elsewhere.

```bash
# Run all three milestones after finishing the flow.
export SKY130_MODELS="$HOME/projects/silicon/oss-cad-suite/examples/eqy/spm"
flow/sky130hd/simulate.sh
```

Pass `rtl`, `1_2_yosys` or `6_final` as an argument for one milestone. The script checks the printed bench summaries. Inspect individual logs in build/sky130hd-sim. The benches run without delay annotation. Use extracted static timing to evaluate the 50 ns clock.

The installed EQY cell model has a bare label after the bleeder cell's closing preprocessor directive at line 49162. Icarus rejected the unmodified file. The script comments that label in an ignored copy and sets UNIT_DELAY to empty. It leaves the installed model, design and ORFS outputs untouched.

## Reproduce the LVS investigation

The stock `run_sky130hd lvs` step above creates 6_final.cdl before it fails while parsing the combined library. Keep the original failure log. From the project root, run the following additional check after that step.

```bash
# Use a temporary deck and reference in build/sky-lvs.
ORFS="$ORFS" flow/sky130hd/check_lvs.sh
```

The [helper](check_lvs.sh) verifies the original deck checksum. The [reference builder](lvs_reference.py) copies Matrix and all recursively referenced subcircuits from the ORFS CDL inputs, including the tap and diode definitions. It assumes the ORFS syntax for this version. The script writes a separate deck, extracted circuit and comparison log under build/sky-lvs. KLayout writes tapcheck.lvsdb beside 6_final.gds. The helper requires KLayout's explicit match message.

Compare the deck with the original using `diff -u "$ORFS/platforms/sky130hd/lvs/sky130hd.lylvs" build/sky-lvs/tapcheck.lylvs`. See the [results and limitations](../../baseline/sky130hd/README.md#physical-verification) before interpreting the match.
