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
