# 3×3 Systolic Array RTL to GDSII

A 3×3 systolic matrix multiplier written in Verilog for ECE460M Lab 6. Nine processing elements (PEs) stream operands across the array and accumulate 8-bit custom floating-point products. The current repository contains the RTL and simulation testbenches; physical design results will be added as the RTL-to-GDSII flow progresses.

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

The original Vivado project and generated simulation/synthesis files are not included. The physical design flow, constraints, technology files, reports, and layout are not yet part of this repository.
