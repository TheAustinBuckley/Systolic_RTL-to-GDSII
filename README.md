# 3×3 Systolic Array RTL to GDSII

A 3×3 systolic matrix multiplier written in Verilog for ECE460M Lab 6. Nine processing elements (PEs) stream operands across the array and accumulate 8-bit custom floating-point products. Both implementations use the same RTL and testbenches. Each run starts with a square core, 35% target utilization and 0.50 placement density.

## Compare the two implementations

| Result | [ASAP7](baseline/README.md) | [SKY130 HD](baseline/sky130hd/README.md) |
| --- | ---: | ---: |
| Reproduce | [ASAP7 guide](flow/README.md) | [SKY130 HD guide](flow/sky130hd/README.md) |
| Clock target | 100 MHz | 20 MHz |
| Library for reported results | Slow, 0.63 V, 100 °C | Typical, 1.80 V, 25 °C |
| Synthesized cells | 13,622 | 12,155 |
| Die side | 67.43 µm | 506.845 µm |
| Final cell area excluding fill | 1,499.26 µm² | 90,768.3 µm² |
| Final core utilization | 35.09% | 38.52% |
| Clock sinks / initial CTS buffers | 323 / 24 | 323 / 43 |
| Routed wire length | 44,066 µm | 333,482 µm |
| Extracted setup slack | +3.640 ns | +22.983 ns |
| Extracted hold slack | +0.059 ns | +0.344 ns |
| Estimated power at target clock | 0.167 mW | 1.123 mW |
| RTL, mapped and final functional benches | Passed | Passed |
| Final router / antenna violations | 0 / 0 | 0 / 0 |
| KLayout DRC markers | [10,905 open](baseline/README.md#independent-klayout-drc) | [0 with enabled checks](baseline/sky130hd/README.md#physical-verification) |
| LVS | No bundled deck | Stock command failed, adapted check matched |
| Layout | [ASAP7 GDSII](baseline/6_final.gds) | [SKY130 HD GDSII](baseline/sky130hd/6_final.gds) |

The SKY130 HD implementation uses fewer mapped cells but about 60.5 times the cell area. Both critical setup paths lead from the cycle counter into a processing element accumulator. The different clock periods and process corners make slack and vectorless power unsuitable for ranking the technologies directly. Neither run targets maximum frequency.

**Verification limits** — The [ASAP7 investigation](baseline/README.md#what-to-investigate-before-optimizing-asap7) traces 9,477 markers to power-grid vias. The SKY130 HD deck disables front-end checks. Its [additional LVS check](baseline/sky130hd/README.md#physical-verification) needed a filtered reference and an adapted extraction deck. Neither baseline establishes fabrication readiness.

| ASAP7 routing | SKY130 HD routing |
| --- | --- |
| ![ASAP7 routing](baseline/final_routing.webp) | ![SKY130 HD routing](baseline/sky130hd/final_routing.webp) |

Each image is scaled to fit its column.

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
flow/          ASAP7 configuration and shared screenshot hook
flow/sky130hd/ SKY130 HD configuration and verification scripts
baseline/      ASAP7 results and issue analysis
baseline/sky130hd/  SKY130 HD results and issue analysis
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

Run the flow from this repository with a separate OpenROAD Flow Scripts checkout. Its ASAP7 and SKY130 HD platforms supply separate libraries and routing rules. Keep each experiment in a separate FLOW_VARIANT so that the baseline remains available for comparison.
