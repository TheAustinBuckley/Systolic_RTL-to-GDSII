# Matrix on SKY130 HD

This 20 MHz baseline uses the same nine processing elements and floating-point arithmetic as the [ASAP7 baseline](../README.md). See the [run guide](../../flow/sky130hd/README.md) for commands and interface assumptions. No RTL changes, pipelining or manual PPA tuning were applied.

## From Verilog to routing

Yosys mapped [12,155 cells](synth_stat.txt) with 82,957.06 µm² of area and reported zero structural problems. Both platforms mapped 117 full adders and 516 half adders. The other cells differ because each library provides different gates and drive strengths. Both testbenches passed on the RTL and synthesized netlist, including all 31 extended tests.

The floorplanner snapped the lower-left core corner from (10, 10) to (10.12, 10.88) µm to match legal sites. Placement finished without padding or edge-spacing errors. Clock tree synthesis inserted 43 buffers for 323 sinks, with three buffers along each sink path before subsequent repairs.

Global routing reported 24.98% resource usage and zero overflow. OpenROAD's antenna repair reduced nine violations to two, then zero, inserting two diodes. Antenna checks look for potential charge buildup during fabrication. They are distinct from signal timing checks.

## Warnings to understand

- The resizer reported 56 single-pin nets. Tracing them through the synthesized Verilog identified 40 unused SUM and 16 unused COUT outputs of sky130_fd_sc_hd__ha_1. The other output of each half adder can still be used.
- OpenROAD warned that it skipped LEF58_ENCLOSURE entries without CUTCLASS on mcon and via through via4. Check the independent KLayout results before drawing conclusions about enclosure rules.
- The initial timing estimate used wire-load models. The final timing report uses parasitics extracted after routing.
- Icarus rejected a stray preprocessor label in the local EQY cell models. The [simulation helper](../../flow/sky130hd/simulate.sh) handles it in a temporary copy.

## Extracted results

Detailed routing reduced the violation count from 8,949 to 5,889, 5,302, 910, 19, 1, 1 and 0. Two more antenna repairs added two more diodes. The second routing pass reduced 130 violations to 16, 8 and 0. The final antenna checks reported zero pin and net violations. The GDS merge reported no orphan cells.

The [final netlist simulation](../../flow/sky130hd/simulate.sh) passed both benches, including all 31 extended tests. These checks use zero-delay functional cell models.

| Stage | Worst setup slack (ns) | Worst hold slack (ns) |
| --- | ---: | ---: |
| Floorplan | 24.77 | 0.14 |
| Detailed placement | 23.24 | 0.40 |
| Clock tree | 23.16 | 0.32 |
| Global routing | 20.95 | 0.36 |
| Extracted routing | 22.98 | 0.34 |

In the [final report](6_finish.rpt), the slowest setup path starts at `cycles[0]` and ends at `bx20.acc[4]`. Trace the cycle-dependent operand selection feeding the processing element. The shortest hold margin runs from the synchronous reset input to `saved_b11[0]` and depends on the minimum input delay assumption. Both total negative slacks are zero. There were no reported slew, capacitance or fanout violations.

| Quantity | Baseline |
| --- | ---: |
| Die dimensions | 506.845 × 506.845 µm |
| Core area | 235,631 µm² |
| Standard-cell area excluding fill | 90,768.3 µm² |
| Final utilization | 38.52% |
| Routed wire length | 333,482 µm |
| Vectorless power estimate at 20 MHz | 1.123 mW |

The 35% target governs initial sizing. Tap cells, clock buffers and repair cells contribute to the final utilization. The power estimate uses default activity. This one typical corner cannot establish timing across voltage, temperature and process variation.

Inspect [placement](final_placement.webp), [clock tree](cts_default_core_clk.webp), [routing](final_routing.webp), [worst path](final_worst_path.webp) and [merged GDSII](6_final.gds). OpenROAD reported empty IR drop and congestion heat maps and a missing Liberty model for sky130_ef_sc_hd__decap_12. The final DEF contains no instances of that decap.

![Routed SKY130 HD block](final_routing.webp)

## Physical verification

**DRC** — The unchanged ORFS KLayout deck produced [zero markers](6_drc.lyrdb). It enables back-end and off-grid checks and disables front-end checks. The public report copy uses a relative path for the deck. No rules were waived. The SKY130 HD and ASAP7 decks check different sets of rules.

**Stock LVS** — The ORFS target stopped before comparison. KLayout counted the slash separator in an unused spare-cell instance as an extra connection. Removing only that separator exposed unsupported resistor values written as `short` elsewhere in the library. The generated Matrix CDL does not use those cells.

**Additional LVS diagnostic** — The [replay procedure](../../flow/sky130hd/README.md#reproduce-the-lvs-investigation) yielded a match for Matrix and 160 logic cell types. The following steps explain why this result depends on changes to the comparison setup.

1. Keep Matrix and all 162 referenced CDL masters. With the bundled deck, KLayout matched 158 logic cell types. Two gates differed and the schematic had two extra empty definitions for tap and diode cells.
2. Simplify the schematic as well as the extracted netlist. For a21oi_2 and a21boi_2, the CDL uses multiplicity two for a transistor stack. The layout uses two symmetric branches with distinct internal nodes. KLayout identified symmetric nets in these gates and combined parallel devices. All 160 logic cell types then matched, leaving VNB and VSS unmatched at the top.
3. Inspect the physical taps. The original substrate layer 236/0 has no shape inside the tap master. The diagnostic includes p-type taps outside n-well in the substrate layer, retaining the deck's contact and metal connectivity checks. It does not equate VSS and VNB by name. KLayout then matched the top level as well.

The original deck, generated layout, CDL and RTL remain unchanged. The diagnostic uses the existing single-substrate assumption. Empty tap and diode subcircuits simplify away, so the result does not verify those cells transistor by transistor. This is an engineering cross-check with a locally adapted deck. Full process signoff would require qualified decks and additional timing corners.

The [diagnostic LVS database](tapcheck.lvsdb.gz) contains the cross-reference for all 161 matched circuits. Decompress it before opening it in KLayout. The helper reproduced the match on a second run.
