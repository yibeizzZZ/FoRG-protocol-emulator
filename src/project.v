// Three IHP 256x16 single-port macros and a tiny read/write checker.
// Not the Protocol Oracle. The macros stay black boxes for synthesis.

`default_nettype none

// Macros are direct children of the top. src/config.json names them imem0, imem1, and sat.
module tt_um_protocol_oracle_sram3 (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire start = ui_in[0];
    localparam S_IDLE = 3'd0;
    localparam S_WR   = 3'd1;
    localparam S_RD   = 3'd2;
    localparam S_WAIT = 3'd3;
    localparam S_CAP  = 3'd4;
    localparam S_DONE = 3'd5;

    reg        done, pass;
    reg [2:0] state;
    reg [1:0] which;
    reg [1:0] slot;
    reg       men, wen, ren;
    reg [7:0] addr;
    reg [15:0] din;
    reg [15:0] want;
    wire [15:0] dout0, dout1, dout2;
    wire [15:0] dout = (which == 2'd0) ? dout0 : (which == 2'd1) ? dout1 : dout2;

    function [15:0] pat;
        input [1:0] m;
        input [1:0] s;
        begin
            pat = {6'b0, m, s, 6'h15};
        end
    endfunction

    function [7:0] waddr;
        input [1:0] s;
        begin
            waddr = (s == 2'd0) ? 8'h00 : (s == 2'd1) ? 8'h07 : 8'hB6;
        end
    endfunction

    wire go0 = men && (which == 2'd0);
    wire go1 = men && (which == 2'd1);
    wire go2 = men && (which == 2'd2);

    RM_IHPSG13_1P_256x16_c2_bm_bist imem0 (
        .A_CLK(clk), .A_MEN(go0), .A_WEN(wen), .A_REN(ren),
        .A_ADDR(addr), .A_DIN(din), .A_DLY(1'b1), .A_DOUT(dout0),
        .A_BM(16'hFFFF),
        .A_BIST_CLK(1'b0), .A_BIST_EN(1'b0), .A_BIST_MEN(1'b0),
        .A_BIST_WEN(1'b0), .A_BIST_REN(1'b0), .A_BIST_ADDR(8'h00),
        .A_BIST_DIN(16'h0000), .A_BIST_BM(16'h0000)
    );
    RM_IHPSG13_1P_256x16_c2_bm_bist imem1 (
        .A_CLK(clk), .A_MEN(go1), .A_WEN(wen), .A_REN(ren),
        .A_ADDR(addr), .A_DIN(din), .A_DLY(1'b1), .A_DOUT(dout1),
        .A_BM(16'hFFFF),
        .A_BIST_CLK(1'b0), .A_BIST_EN(1'b0), .A_BIST_MEN(1'b0),
        .A_BIST_WEN(1'b0), .A_BIST_REN(1'b0), .A_BIST_ADDR(8'h00),
        .A_BIST_DIN(16'h0000), .A_BIST_BM(16'h0000)
    );
    RM_IHPSG13_1P_256x16_c2_bm_bist sat (
        .A_CLK(clk), .A_MEN(go2), .A_WEN(wen), .A_REN(ren),
        .A_ADDR(addr), .A_DIN(din), .A_DLY(1'b1), .A_DOUT(dout2),
        .A_BM(16'hFFFF),
        .A_BIST_CLK(1'b0), .A_BIST_EN(1'b0), .A_BIST_MEN(1'b0),
        .A_BIST_WEN(1'b0), .A_BIST_REN(1'b0), .A_BIST_ADDR(8'h00),
        .A_BIST_DIN(16'h0000), .A_BIST_BM(16'h0000)
    );

    always @(posedge clk) begin
        if (!rst_n) begin
            state <= S_IDLE;
            which <= 2'd0;
            slot <= 2'd0;
            men <= 1'b0;
            wen <= 1'b0;
            ren <= 1'b0;
            addr <= 8'h00;
            din <= 16'h0000;
            want <= 16'h0000;
            done <= 1'b0;
            pass <= 1'b0;
        end else begin
            men <= 1'b0;
            wen <= 1'b0;
            ren <= 1'b0;
            case (state)
                S_IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        which <= 2'd0;
                        slot <= 2'd0;
                        pass <= 1'b1;
                        state <= S_WR;
                    end
                end
                S_WR: begin
                    men <= 1'b1;
                    wen <= 1'b1;
                    addr <= waddr(slot);
                    din <= pat(which, slot);
                    if (slot == 2'd2) begin
                        slot <= 2'd0;
                        state <= S_RD;
                    end else
                        slot <= slot + 2'd1;
                end
                S_RD: begin
                    men <= 1'b1;
                    ren <= 1'b1;
                    addr <= waddr(slot);
                    want <= pat(which, slot);
                    state <= S_WAIT;
                end
                S_WAIT: state <= S_CAP;
                S_CAP: begin
                    if (dout !== want)
                        pass <= 1'b0;
                    if (slot == 2'd2) begin
                        slot <= 2'd0;
                        if (which == 2'd2)
                            state <= S_DONE;
                        else begin
                            which <= which + 2'd1;
                            state <= S_WR;
                        end
                    end else begin
                        slot <= slot + 2'd1;
                        state <= S_RD;
                    end
                end
                S_DONE: done <= 1'b1;
                default: state <= S_IDLE;
            endcase
        end
    end
    assign uo_out  = {6'b0, pass, done};
    assign uio_out = 8'h00;
    assign uio_oe  = 8'h00;
    wire _unused = &{ena, uio_in, ui_in[7:1], 1'b0};
endmodule

`default_nettype wire
