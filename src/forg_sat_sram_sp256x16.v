// Portable 256×16 single-port synchronous SRAM (FPGA-inferred block RAM).
// Read: rd_en + rd_addr @ cycle N → rd_valid + rd_data @ N+1 (registered BRAM output).
// Write: wr_en @ cycle N → array updated @ posedge N (visible to reads @ N+1).
// ASIC: replace this module with RM_IHPSG13_1P_256x16_c2_bm_bist (same cycle semantics).

`default_nettype none

module forg_sat_sram_sp256x16 (
    input  wire        clk,
    input  wire        rst,
    input  wire        wr_en,
    input  wire [ 7:0] wr_addr,
    input  wire [15:0] wr_data,
    input  wire        rd_en,
    input  wire [ 7:0] rd_addr,
    output reg         rd_valid,
    output reg  [15:0] rd_data
);

`ifdef ASIC_SRAM
    wire        mac_wen = wr_en && !rst;
    wire        mac_ren = rd_en && !mac_wen;
    wire [15:0] mac_dout;
    reg         mac_ren_d;

    (* keep *)
    RM_IHPSG13_1P_256x16_c2_bm_bist u_macro (
        .A_CLK(clk),
        .A_MEN(mac_wen | mac_ren),
        .A_WEN(mac_wen),
        .A_REN(mac_ren),
        .A_ADDR(mac_wen ? wr_addr : rd_addr),
        .A_DIN(wr_data),
        .A_DLY(1'b1),
        .A_DOUT(mac_dout),
        .A_BM(16'hFFFF),
        .A_BIST_CLK(1'b0),
        .A_BIST_EN(1'b0),
        .A_BIST_MEN(1'b0),
        .A_BIST_WEN(1'b0),
        .A_BIST_REN(1'b0),
        .A_BIST_ADDR(8'h00),
        .A_BIST_DIN(16'h0000),
        .A_BIST_BM(16'h0000)
    );

    always @(posedge clk) begin
        if (rst) begin
            mac_ren_d <= 1'b0;
            rd_valid <= 1'b0;
            rd_data <= 16'h0000;
        end else begin
            mac_ren_d <= mac_ren;
            rd_valid <= mac_ren_d;
            if (mac_ren_d)
                rd_data <= mac_dout;
        end
    end
`else
    (* ram_style = "block" *)
    reg [15:0] mem [0:255];

    reg        rd_en_d;
    reg [ 7:0] rd_addr_r;

    always @(posedge clk) begin
        if (wr_en && !rst)
            mem[wr_addr] <= wr_data;

        if (rst) begin
            rd_en_d    <= 1'b0;
            rd_addr_r  <= 8'h0;
            rd_valid   <= 1'b0;
            rd_data    <= 16'h0;
        end else begin
            rd_en_d <= rd_en;
            if (rd_en)
                rd_addr_r <= rd_addr;

            rd_valid <= rd_en_d;
            rd_data  <= mem[rd_addr_r];
        end
    end

`endif

`ifndef ASIC_SRAM
`ifdef ORACLE_SAT_INIT_ZERO
`ifndef FORG_SAT_INIT_ZERO
`define FORG_SAT_INIT_ZERO
`endif
`endif
`ifdef FORG_SAT_INIT_ZERO
    integer i;
    initial for (i = 0; i < 256; i = i + 1) mem[i] = 16'h0;
`endif
`endif

endmodule