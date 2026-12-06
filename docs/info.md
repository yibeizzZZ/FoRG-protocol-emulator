# Three-SRAM physical experiment

Diagnostic branch `physical-cmos5l-sram3-m4diag`. Eight-by-four CMOS5L project. Three `RM_IHPSG13_1P_256x16_c2_bm_bist` macros and a write/read checker. Full-height Metal4 stripes, the geometry from commit `43cb1ad`. No TopMetal1 and no TopVia1. This is not the Protocol Oracle and it is not a fabrication submission.

`RUN_IRDROP_REPORT` is 0 only here. `analyze_power_grid` treats the SRAM LEF `LAYER Metal4 SPACING` bar as a short and aborts before GDS. The 25 rectangles are already recorded on run 47679348961. KLayout and Tiny Tapeout precheck are the checks this branch is for. A green GDS job is not a physical pass.

`ui[0]` starts the checker. `uo[0]` is done. `uo[1]` is pass.
