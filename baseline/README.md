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

## Independent KLayout DRC

**Open issues remain.** The [lower-memory run](../flow/README.md#klayout-on-memory-limited-wsl) completed in about 41 minutes. Load the [marker database](flat.lyrdb) alongside [6_final.gds](6_final.gds) in KLayout. This public copy uses a relative script path in the generator metadata. All markers are preserved and none are waived. The original output remains in the local build directory.

| Rule | Database entries |
| --- | ---: |
| V4.M5.AUX.2 | 6,318 |
| V2.M3.AUX.2 | 3,159 |
| M1.S.2 (blank category in the deck) | 394 |
| V1.S.4 | 383 |
| LIG.S.4-5 | 323 |
| M1.S.6 | 115 |
| M4.S.5 | 98 |
| GATE.ACTIVE.S.4 | 92 |
| V5.M6.AUX.2 | 9 |
| M4.S.3 | 8 |
| M4.S.4 | 4 |
| M1.S.4-5 | 2 |
| **Total** | **10,905** |

These counts refer to database entries. One entry in a repeated cell can appear at multiple locations. For example, the V5.M6.AUX.2 check logged 825 flat shapes across nine entries.

Start with the power grid. All 9,477 markers in the first two rows match via positions in the final DEF special nets. At each of 3,159 stripe sites, the V2 marker is centered on the VIA23 array and two V4 markers sit 29 nm to either side of the VIA45 center. For example, inspect (6.918, 33.750) µm. The deck checks whether a via matches the width of the metal above it. Review the PDN via arrays and metal widths before adjusting signal routing.

As a separate diagnostic, placing one copy of each of the 92 referenced cell types 5 µm apart reproduced GATE.ACTIVE.S.4 in AO211x2 and LIG.S.4-5 in DFFHQx4. The block contains 92 and 323 instances respectively. These two checks can trigger within isolated library cells. The spacing markers still require individual review. The router and KLayout check different geometry and rules. No LVS deck was available in this platform.

## What to investigate before optimizing ASAP7

OpenROAD's detailed router evaluates routing against its technology and cell abstracts. KLayout checks polygons in the merged GDSII, including the power grid and geometry inside library cells. The two checks cover different rules and shapes. A zero router count can coexist with the findings above.

| Investigation | Entries | Evidence and next step |
| --- | ---: | --- |
| Power distribution | 9,477 | The V2 and V4 coordinates align with the M2-to-M5 stacks. Inspect the via cuts and stripe widths in the platform PDN strategy. Recheck connectivity and IR drop after any change. |
| Library geometry | 415 | Two rules reproduced in isolated cells. Check the cell version against the deck before considering any waiver. |
| Metal and via spacing | 1,004 | Inspect representative M1, V1 and M4 locations. Compare one placement or routing change per experiment. |
| V5.M6.AUX.2 | 9 | Inspect the three via cell definitions and account for repeated instances. |

The first two groups account for 90.7% of entries. These observations identify where to investigate. They do not establish that the PDK itself is defective or that the markers are harmless.

Of the 1,004 spacing entries, only ten are within 0.2 µm of the die boundary. All ten are M4.S.5 and two sit near the right-edge c22 outputs. The 227 signal pins have a minimum center spacing of 96 nm. A trial with `PLACE_PINS_ARGS="-min_distance 4 -min_distance_in_tracks"` would request 192 nm and primarily test boundary access. A separate cell-padding trial could probe internal pin access. Neither experiment changes the baseline here.

The bundled platform lacks a KLayout LVS deck. The functional simulations check the netlists before GDS extraction and cannot establish layout connectivity.
