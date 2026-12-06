// 256 x 16 single-port synchronous SAT (Speculative Action Table).
// 1-cycle read latency: rd_req @ N -> rd_valid + rd_data @ N+1.
// ASIC: replace forg_sat_sram_sp256x16 with RM_IHPSG13_1P_256x16_c2_bm_bist (same ports).

`default_nettype none

module forg_sat_mem (
    input  wire        clk,
    input  wire        rst,

    input  wire        wr_en,
    input  wire [ 7:0] wr_addr,
    input  wire [15:0] wr_data,

    input  wire        rd_req,
    input  wire [ 7:0] rd_addr,
    output wire        rd_valid,
    output wire [15:0] rd_data
);

    forg_sat_sram_sp256x16 u_sram (
        .clk(clk),
        .rst(rst),
        .wr_en(wr_en),
        .wr_addr(wr_addr),
        .wr_data(wr_data),
        .rd_en(rd_req),
        .rd_addr(rd_addr),
        .rd_valid(rd_valid),
        .rd_data(rd_data)
    );

endmodule