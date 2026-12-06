# Unified ASIC physical hardening

`tt_um_protocol_oracle_u` on an 8×4 CMOS5L tile. Three `RM_IHPSG13_1P_256x16_c2_bm_bist` macros, placed as on the three-SRAM diagnostic: engine 0 imem at (3.36, 3.78), engine 1 imem at (250.64, 3.78), SAT at (497.92, 3.78), orientation `FS`. The RTL files are the frozen sources. This is not a fabrication submission.

`RUN_IRDROP_REPORT` is 0. `analyze_power_grid` reports `PSM-0043` where a full-height Metal4 VPWR stripe crosses `LAYER Metal4 SPACING 0.21` between `VDD!` and `VDDARRAY!`. The macro GDS has no Metal4 and no Via3 there. The diagnostic run 47698074184 passed KLayout and Tiny Tapeout precheck with that geometry. Turning the report off is not a PSM pass. The record is `docs/lef_metal4_obstruction.md`.
