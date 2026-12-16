# Matrix on ASAP7

This is the first block implementation at 100 MHz. See the [run instructions](../flow/README.md) for the assumptions and commands. All figures below use the default adder mapping and the slow RVT library. The RTL was unchanged.

## Tools and inputs

- OpenROAD Flow Scripts `6101364b2d7909dd797e1e3e7f80695401cfa4e4`, bundled ASAP7, four threads in WSL2 Ubuntu.
- Yosys 0.71+post, OpenROAD 26Q2-1164-g08f67ee5ec and KLayout 0.30.7.
- [Design configuration](../flow/config.mk) and [timing constraints](../flow/constraint.sdc). The clock period is 10,000 ps. The 35% target determines initial core size. Placement density is a separate setting.
- Both RTL and mapped netlist simulations passed the sample cases and all 31 extended tests. Yosys reported zero structural problems.

## Following the design through the flow

Synthesis mapped 13,622 cells with 1,498.42 µm² of cell area. The clock tree initially connected 323 sinks through 24 buffers, with three buffer stages per sink. Subsequent timing repairs can change the buffer count.

The table tracks the least setup and hold margins in each stage report. The critical endpoints can change between rows. Before routing, the tools estimate wire delays.

| Stage | Setup slack (ps) | Hold slack (ps) |
| --- | ---: | ---: |
| Floorplan | 3942.38 | 67.85 |
| Detailed placement | 3663.92 | 86.38 |
| Clock tree | 3643.58 | 53.57 |
| Global routing | 3305.40 | 50.88 |
| Extracted routing | 3639.90 | 58.85 |

## Reading the final results

The [final timing and power report](6_finish.rpt) uses extracted wire parasitics. Both setup and hold total negative slack were zero. OpenROAD reported zero slew, capacitance and fanout violations. The slowest setup path starts at `cycles[2]` and ends at `bx01.acc[3]`. Trace how the cycle counter selects operands before the PE computes its next accumulator value. The shortest hold margin is from input `a01[3]` to its saved register, so the assumed minimum input delay matters.

| Quantity | Baseline |
| --- | ---: |
| Block dimensions | 67.43 × 67.43 µm |
| Core area | 4,272.84 µm² |
| Standard-cell area excluding fill | 1,499.26 µm² |
| Core utilization | 35.09% |
| Routed wire length | 44,066 µm |
| Estimated total power at 100 MHz | 167.37 µW |

Power uses the flow's default switching assumptions. No workload activity file was supplied. Keep the same assumptions when comparing runs. See [synthesis statistics](synth_stat.txt), [placement](final_placement.webp), [clock tree](cts_default_core_clk.webp), [worst path](final_worst_path.webp) and [merged GDSII](6_final.gds).

## Routing and checks

Global routing reported zero overflow. Detailed routing went from 3,128 violations to 307, 157, 1 and finally 0. The antenna check reported zero pin and net violations. The platform did not identify an antenna diode for repair. The 56 single-pin warnings trace to unused adder outputs in the synthesis netlist (40 SN and 16 CON). KLayout warned about the DEF and reader database units (1 nm and 0.25 nm). All LEF cells matched GDS cells and no orphan cells were reported.

## Fast-corner hold check

A [separate timing check](../flow/README.md#optional-timing-cross-check) reused the routed block and the same extracted wire parasitics. It reproduced the slow-corner slack above. With fast RVT cells (0.77 V, 0 °C), setup slack was +6,862.19 ps and hold slack was +34.83 ps. Both total negative slacks were zero. The tightest hold path forwards bit 7 from `bx00.bout` to `bx10.bout`. Check this short PE-to-PE path when changing placement or clock buffering. Increasing the clock period alone cannot fix a same-edge hold failure. This comparison varies the cell libraries only and does not sweep RC corners.
