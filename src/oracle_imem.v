// Private 256x16 instruction memory. LOAD owns the port; RUN fetch is a
// registered read (request cycle N, instr_valid and data cycle N+1).
// The array is not cleared on reset.

`default_nettype none

module oracle_imem (
    input  wire        clk,
    input  wire        rst,

    input  wire        load_mode,
    input  wire        host_we,
    input  wire [ 7:0] host_addr,
    input  wire [15:0] host_wdata,

    input  wire        fetch_en,
    input  wire [ 7:0] fetch_addr,
    output reg  [15:0] instr,
    output reg         instr_valid
);

`ifdef ASIC_SRAM
    // IHP single-port macro. REN/ADDR are stable through the cycle before the
    // capturing edge. instr is the macro DOUT one cycle later, matching the
    // registered read above.
    wire        mac_wen = load_mode && host_we;
    wire        mac_ren = !load_mode && fetch_en;
    wire [15:0] mac_dout;
    reg         mac_ren_d;

    (* keep *)
    RM_IHPSG13_1P_256x16_c2_bm_bist u_macro (
        .A_CLK(clk),
        .A_MEN(mac_wen | mac_ren),
        .A_WEN(mac_wen),
        .A_REN(mac_ren),
        .A_ADDR(mac_wen ? host_addr : fetch_addr),
        .A_DIN(host_wdata),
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
            instr_valid <= 1'b0;
            instr <= 16'h0000;
        end else begin
            mac_ren_d <= mac_ren;
            instr_valid <= mac_ren_d;
            if (mac_ren_d)
                instr <= mac_dout;
        end
    end
`else
    reg [15:0] mem [0:255];
    reg        pend;
    reg [ 7:0] pend_addr;

    always @(posedge clk) begin
        if (rst) begin
            pend <= 1'b0;
            instr_valid <= 1'b0;
            instr <= 16'h0000;
        end else begin
            instr_valid <= 1'b0;
            if (load_mode && host_we)
                mem[host_addr] <= host_wdata;

            if (!load_mode && fetch_en) begin
                pend <= 1'b1;
                pend_addr <= fetch_addr;
            end else
                pend <= 1'b0;

            if (pend && !load_mode) begin
                instr <= mem[pend_addr];
                instr_valid <= 1'b1;
            end
        end
    end

`ifndef SYNTHESIS
    // LOAD and fetch are mutually exclusive. A host write outside LOAD is
    // ignored by the write condition above; that is specified behavior.
    always @(posedge clk) begin
        if (!rst && load_mode && fetch_en)
            $error("oracle_imem: LOAD owns the port; fetch_en must be low");
    end
`endif
`endif

endmodule

`default_nettype wire