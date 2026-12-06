// SPI Mode 0 target (CPOL=0, CPHA=0), MSB first.
// CS, SCLK, and MOSI are synchronized into clk. SCLK is never used raw.
// No SAT constants live here. The response byte is whatever tx_load presents.
//
// A frame is 24 rising edges while CS is low:
//   0..7   key, first bit is key[7]
//   8..14  turnaround, MOSI ignored
//   15     final decision bit
//   16..23 response on MISO, launched on the falling edge before each sample
//
// Assumption: SCLK high and SCLK low each last at least four clk cycles, and
// MOSI is stable for that whole high time. The 2-flop synchronizer then sees
// every edge. A shorter pulse can be missed. That miss is not repaired here.

`default_nettype none

module oracle_spi_target (
    input  wire        clk,
    input  wire        rst,

    input  wire        cs_n,
    input  wire        sclk,
    input  wire        mosi,
    output reg         miso,
    output wire        miso_oe,
    input  wire        miso_od,

    output reg         cs_active,
    output reg         key_valid,
    output reg  [ 7:0] key_byte,
    output reg         final_level,
    output reg         final_pulse,
    output reg         frame_abort,
    output reg  [ 4:0] nbits,
    output reg         underrun,
    output wire        key_rise,
    output wire        decide_rise,

    input  wire [ 7:0] tx_byte,
    input  wire        tx_load,
    input  wire [ 4:0] decision_at,
    output reg         pend_trig
);

    reg [1:0] cs_ff, sclk_ff, mosi_ff;
    reg       sclk_d;
    reg [7:0] key_shift;
    reg [7:0] tx;
    reg       tx_has;
    reg [3:0] resp_i;
    reg       in_resp;
    reg       miso_oe_r;

    wire cs_sync   = cs_ff[1];
    wire sclk_sync = sclk_ff[1];
    wire mosi_sync = mosi_ff[1];
    wire sclk_rise = cs_active && sclk_sync && !sclk_d;
    wire sclk_fall = cs_active && !sclk_sync && sclk_d;
    wire [7:0] tx_now = tx_load ? tx_byte : tx;
    wire       tx_ok  = tx_has | tx_load;

    assign miso_oe = miso_oe_r && !(miso_od && miso);
    // Combinational detects of the already-synchronized SCLK. Callers sample
    // these on clk. They do not drive MISO.
    assign key_rise = sclk_rise && (nbits == 5'd7);
    assign decide_rise = sclk_rise && (nbits == decision_at) && (nbits >= 5'd8);

    always @(posedge clk) begin
        if (rst) begin
            cs_ff <= 2'b11;
            sclk_ff <= 2'b00;
            mosi_ff <= 2'b00;
            sclk_d <= 1'b0;
            cs_active <= 1'b0;
            key_valid <= 1'b0;
            key_byte <= 8'h00;
            key_shift <= 8'h00;
            final_level <= 1'b0;
            final_pulse <= 1'b0;
            frame_abort <= 1'b0;
            nbits <= 5'd0;
            underrun <= 1'b0;
            tx <= 8'h00;
            tx_has <= 1'b0;
            pend_trig <= 1'b0;
            resp_i <= 4'd0;
            in_resp <= 1'b0;
            miso <= 1'b0;
            miso_oe_r <= 1'b0;
        end else begin
            cs_ff <= {cs_ff[0], cs_n};
            sclk_ff <= {sclk_ff[0], sclk};
            mosi_ff <= {mosi_ff[0], mosi};
            sclk_d <= sclk_sync;
            final_pulse <= 1'b0;
            frame_abort <= 1'b0;

            if (tx_load) begin
                tx <= tx_byte;
                tx_has <= 1'b1;
            end

            if (cs_sync) begin
                if (cs_active) begin
                    frame_abort <= 1'b1;
                    underrun <= 1'b0;
                end
                cs_active <= 1'b0;
                key_valid <= 1'b0;
                key_shift <= 8'h00;
                nbits <= 5'd0;
                tx_has <= 1'b0;
                pend_trig <= 1'b0;
                in_resp <= 1'b0;
                resp_i <= 4'd0;
                miso <= 1'b0;
                miso_oe_r <= 1'b0;
            end else begin
                cs_active <= 1'b1;
                miso_oe_r <= 1'b1;
                if (sclk_rise && nbits < 5'd24) begin
                    if (nbits < 5'd8) begin
                        key_shift <= {key_shift[6:0], mosi_sync};
                        if (nbits == 5'd7) begin
                            key_byte <= {key_shift[6:0], mosi_sync};
                            key_valid <= 1'b1;
                        end
                    end else if (nbits == decision_at) begin
                        final_level <= mosi_sync;
                        pend_trig <= 1'b1;
                    end
                    nbits <= nbits + 5'd1;
                end
                if (pend_trig) begin
                    final_pulse <= 1'b1;
                    pend_trig <= 1'b0;
                end
                if (sclk_fall && nbits == 5'd16 && !in_resp) begin
                    in_resp <= 1'b1;
                    resp_i <= 4'd1;
                    if (tx_ok) begin
                        miso <= tx_now[7];
                        tx <= {tx_now[6:0], 1'b0};
                        tx_has <= 1'b1;
                    end else begin
                        miso <= 1'b0;
                        underrun <= 1'b1;
                    end
                end else if (sclk_fall && in_resp && resp_i < 4'd8) begin
                    miso <= tx[7];
                    tx <= {tx[6:0], 1'b0};
                    resp_i <= resp_i + 4'd1;
                end
            end
        end
    end

endmodule

`default_nettype wire