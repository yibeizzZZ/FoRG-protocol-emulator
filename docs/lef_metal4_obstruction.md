# LEF Metal4 spacing bar versus the SRAM GDS

This is the physical exception for full-height Metal4 stripes on `RM_IHPSG13_1P_256x16_c2_bm_bist`. It is not a claim that OpenROAD PSM passed.

## Obstruction

`LAYER Metal4 SPACING 0.21` in the macro LEF. The sixteen gap bars are y 39.085–45.205. The first is `RECT 0 39.085 9.62 45.205`. The pin it covers is local x 4.26–7.07: `VDD!` y 0–38.825 and `VDDARRAY!` y 45.465–118.78. The other fifteen partial columns match that y gap. Four `VDD!` columns are full height and have no bar on the pin. `VSS!` columns are full height and sit between the VPWR columns.

`FS` at origin `(ox, 3.78)` with height 118.78 maps LEF y to `3.78 + 118.78 − lef_y`. The bar becomes placed y 77.355–83.475.

## GDS

Flattened macro GDS. Metal4 drawing is (50, 0). Via3 is (49, 0). Metal4 pin is (50, 2) and matches the 56 LEF power ports. Inside every partial-column stripe slice of y 39.085–45.205, Metal4.drawing area is 0 and Via3 area is 0. The same y band on the full-height `VDD!` columns contains both. No `VSS!` x overlaps those VPWR pin columns. The CDL puts `VDDARRAY!` on the array and `VDD!` on the periphery. They are separate pins. The tile ties both to VPWR. The full-height stripe is that tie.

## The 25 PSM-0043 rectangles

Run 47679348961, commit `43cb1ad`, three macros at the coordinates above. Every short is VPWR Metal4, y 77.355–83.475, and is the stripe width on a partial column. Opposite-polarity pin overlap in that DEF was zero. Class for all 25: LEF spacing obstruction only.

| Instance | Placed rectangle (µm) | Local pin x |
|---|---|---|
| imem0 | (7.620, 77.355)–(10.430, 83.475) | 4.26–7.07 |
| imem0 | (30.100, 77.355)–(32.910, 83.475) | 26.74–29.55 |
| imem0 | (52.580, 77.355)–(55.390, 83.475) | 49.22–52.03 |
| imem0 | (75.060, 77.355)–(77.870, 83.475) | 71.70–74.51 |
| imem0 | (154.410, 77.355)–(157.220, 83.475) | 151.05–153.86 |
| imem0 | (176.890, 77.355)–(179.700, 83.475) | 173.53–176.34 |
| imem0 | (188.130, 77.355)–(190.940, 83.475) | 184.77–187.58 |
| imem0 | (199.370, 77.355)–(202.180, 83.475) | 196.01–198.82 |
| imem0 | (233.090, 77.355)–(235.900, 83.475) | 229.73–232.54 |
| imem1 | (254.900, 77.355)–(257.710, 83.475) | 4.26–7.07 |
| imem1 | (277.380, 77.355)–(280.190, 83.475) | 26.74–29.55 |
| imem1 | (299.860, 77.355)–(302.670, 83.475) | 49.22–52.03 |
| imem1 | (322.340, 77.355)–(325.150, 83.475) | 71.70–74.51 |
| imem1 | (412.930, 77.355)–(415.740, 83.475) | 162.29–165.10 |
| imem1 | (435.410, 77.355)–(438.220, 83.475) | 184.77–187.58 |
| imem1 | (457.890, 77.355)–(460.700, 83.475) | 207.25–210.06 |
| sat | (502.180, 77.355)–(504.990, 83.475) | 4.26–7.07 |
| sat | (524.660, 77.355)–(527.470, 83.475) | 26.74–29.55 |
| sat | (547.140, 77.355)–(549.950, 83.475) | 49.22–52.03 |
| sat | (569.620, 77.355)–(572.430, 83.475) | 71.70–74.51 |
| sat | (648.970, 77.355)–(651.780, 83.475) | 151.05–153.86 |
| sat | (671.450, 77.355)–(674.260, 83.475) | 173.53–176.34 |
| sat | (682.690, 77.355)–(685.500, 83.475) | 184.77–187.58 |
| sat | (693.930, 77.355)–(696.740, 83.475) | 196.01–198.82 |
| sat | (727.650, 77.355)–(730.460, 83.475) | 229.73–232.54 |

On this top the same placed origins are `u_e0.u_imem.u_macro`, `u_e1.u_imem.u_macro`, and `u_look.u_sat.u_sram.u_macro`.

## Independent checks

Diagnostic run [47698074184](https://github.com/yibeizzZZ/FoRG-protocol-emulator/actions/runs/47698074184), commit `8a318936ee9b1743a5a46c49488ee81d27e0e5d7`, branch `physical-cmos5l-sram3-m4diag`. PDK ciel `e73adb4045731ddec21634146d536380057f6a26`. Precheck KLayout SG13CMOS5L DRC: 332 categories, 0 items. Pin-label and zero-area: 0 items. Layer check passed, so the user GDS has no TopMetal1 or TopVia1. Router TopMetal1 length was 0. Routing DRC finished at 0. Setup and hold checkers reported no violations. Magic reported 70 illegal overlaps from the LEF abstract. `ERROR_ON_ILLEGAL_OVERLAPS` is 0, which is the setting in the official Tiny Tapeout SRAM example.

Netgen LVS reported “Circuits match uniquely” with the SRAM as a placeholder black box. The CDL was not read. That LVS does not prove the macro interior or that `VDD!` and `VDDARRAY!` are tied only by the intended stripe.

`OpenROAD.IRDropReport` was not run. `RUN_IRDROP_REPORT` is 0. The earlier full-height run 47679348961 is the PSM result for this stripe script: 25 `PSM-0043` shorts, then `PSM-0069`.

## What Tiny Tapeout has published

The official example [ttihp-cmos5l-sram-example](https://github.com/TinyTapeout/ttihp-cmos5l-sram-example) draws the same full-height Metal4 boxes. Its config sets `ERROR_ON_ILLEGAL_OVERLAPS` to 0 and says Magic sees the LEF bar where the GDS has no metal. Run 42110088562 (2026-11-05) passed precheck. Its README still asks for an IR-drop report in which every VPWR and VGND shape is connected. Ken Pettit’s CMOS5L note describes the same Magic bar on a different macro, the 512×32, and also leaves KLayout on. A September 2026 maintainer comment, quoted in that note, describes full-height Metal4 over the SRAM power tracks.

There is no published Tiny Tapeout waiver for skipping `OpenROAD.IRDropReport` on the LibreLane that treats the spacing obstruction as a short. This repository does not change the precheck, the PDK LEF, or the PSM source. The report stays off, and the exception stays this file.
