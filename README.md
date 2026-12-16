# 3×3 Systolic Array RTL to GDSII

A 3×3 systolic matrix multiplier written in Verilog for ECE460M Lab 6. Nine processing elements (PEs) stream operands across the array and accumulate 8-bit custom floating-point products. The [ASAP7 baseline](baseline/README.md) follows this design from RTL through physical implementation. The [flow guide](flow/README.md) includes the commands to reproduce it and inspect individual stages.

**Baseline status** — The routed netlist passed both functional benches and met timing at 100 MHz with slow and fast cells. OpenROAD finished with zero routing violations. The independent [KLayout DRC](baseline/README.md#independent-klayout-drc) has 10,905 unresolved marker entries. LVS was unavailable.

![Routed Matrix block on ASAP7](baseline/final_routing.webp)

## Design

- `Matrix` is the top module. It accepts two 3×3 matrices, a shared exponent bias, and a `start` pulse. It exposes `busy`, `done`, and nine result bytes.
- Each `PE_CFloat8` forwards its A operand right and B operand down on every clock edge while accumulating a local dot product.
- `multiplyCFloat8` and `addCFloat8` implement separate rounding stages for the lab's 8-bit E4M3-like format. They use round-to-nearest, ties-to-even and saturate overflow.
- The array accepts a transaction on a rising edge when idle and asserts `done` after seven computation edges. Outputs are held at zero until completion.

The arithmetic follows the lab's finite-only format and does not implement denormals, infinities, or NaNs. See the RTL comments for zero, underflow, and bias behavior.

## Repository layout

```text
design/        Synthesizable Verilog (all files directly in this folder)
testbenches/   Sample and extended simulation testbenches
flow/          OpenROAD Flow Scripts configuration, SDC and instructions
baseline/      Selected ASAP7 results and analysis
build/         Local simulation and physical design outputs (Git ignored)
```

## Run simulations

With Icarus Verilog installed, from the repository root:

```sh
mkdir -p build
iverilog -g2012 -s matrix_tb -o build/matrix_tb.vvp design/*.v testbenches/matrix_tb.v
vvp build/matrix_tb.vvp
iverilog -g2012 -s matrix_tb_custom -o build/matrix_tb_custom.vvp design/*.v testbenches/matrix_tb_custom.v
vvp build/matrix_tb_custom.vvp
```

The sample bench reports matrix result mismatches. The extended bench covers directed and random cases and prints a pass/fail summary. Both benches use `$finish`, so read their summaries instead of relying on the process exit code alone.

## WSL2 workflow

Clone this repository into the WSL2 Linux filesystem (for example, under `~/projects`) before running Linux EDA tools. Work there, commit results, and push them to GitHub. This avoids building inside `/mnt/d`, where filesystem performance and permission behavior can differ from a native Linux checkout.

Run the flow from this repository with a separate OpenROAD Flow Scripts checkout. Its ASAP7 platform supplies the cell libraries, routing rules and KLayout deck. Keep each experiment in a separate FLOW_VARIANT so that the baseline remains available for comparison.
