// Production RTL candidate. Reference top tt_um_protocol_oracle is unchanged.
// Consolidated Protocol Oracle top. One lookup path serves both engines.
// tt_um_protocol_oracle is not modified and is not instantiated here.
//
// SPI MISO is loaded only from that lookup's commit. The five response-mode
// bits are stored so old config words still decode, and they do not select
// a second shifter path.

`default_nettype none

module tt_um_protocol_oracle_u (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
    wire spi_cs_n = ui_in[0];
    wire spi_sclk = ui_in[1];
    wire spi_mosi = ui_in[2];
    wire cfg_cs   = ui_in[3];
    wire cfg_sclk = ui_in[4];
    wire cfg_mosi = ui_in[5];
    wire miso_od  = ui_in[6];
    wire rst1_pin = ui_in[7];
    wire rst = ~rst_n | ~ena;

    wire load0, run0, load1, run1, rst1;
    wire host_we0, host_we1, sat_we;
    wire [7:0] host_addr0, host_addr1, sat_waddr;
    wire [15:0] host_wdata0, host_wdata1, sat_wdata;
    wire seq_mode, fast_commit, early_seq, prefetch;
    wire [4:0] decision_at, key_at, pred_at_reg;
    wire [7:0] own0, la_mask, la_match;
    wire pred_use_reg, use_match, dest_miso, auto_en, auto_eng, pred_en;
    wire cfg_ack, cfg_err;

    oracle_cfg_u u_cfg (
        .clk(clk), .rst(rst),
        .cfg_cs(cfg_cs), .cfg_sclk(cfg_sclk), .cfg_mosi(cfg_mosi),
        .load0(load0), .run0(run0), .load1(load1), .run1(run1), .rst1(rst1),
        .host_we0(host_we0), .host_we1(host_we1), .sat_we(sat_we),
        .host_addr0(host_addr0), .host_addr1(host_addr1), .sat_waddr(sat_waddr),
        .host_wdata0(host_wdata0), .host_wdata1(host_wdata1), .sat_wdata(sat_wdata),
        .seq_mode(seq_mode), .fast_commit(fast_commit),
        .early_seq(early_seq), .prefetch(prefetch),
        .decision_at(decision_at), .own0(own0),
        .key_at(key_at), .pred_at(pred_at_reg), .pred_use_reg(pred_use_reg),
        .use_match(use_match), .dest_miso(dest_miso),
        .auto_en(auto_en), .auto_eng(auto_eng), .pred_en(pred_en),
        .la_mask(la_mask), .la_match(la_match),
        .cfg_ack(cfg_ack), .cfg_err(cfg_err)
    );

    wire [4:0] pred_at = pred_use_reg ? pred_at_reg : decision_at;
    wire sample_stb, pred_stb, pred_bit;
    wire [7:0] sample;
    wire issue;
    wire [7:0] watch_key;

    oracle_u_extract u_ext (
        .clk(clk), .rst(rst),
        .cs_n(spi_cs_n), .sclk(spi_sclk), .mosi(spi_mosi),
        .key_at(key_at), .pred_at(pred_at),
        .sample_stb(sample_stb), .sample(sample),
        .pred_stb(pred_stb), .pred_bit(pred_bit)
    );
    oracle_u_watch u_watch (
        .sample_stb(sample_stb), .sample(sample),
        .mask(la_mask), .match(la_match), .use_match(use_match),
        .issue(issue), .key(watch_key)
    );

    wire cs_active, key_valid, final_level, final_pulse, frame_abort;
    wire [7:0] key_byte;
    wire miso, miso_oe;
    wire ready0, ready1, rej_fw0, rej_fw1, rej_auto, sat_reject;
    wire commit0, commit1;
    wire [7:0] byte0, byte1;
    wire [1:0] tag_out0, tag_out1;
    wire halted0, armed0;
    wire prep0, prep1, cmt0, cmt1, cpred0, cpred1;
    wire [7:0] pkey0, pkey1;
    wire [7:0] e0_out, e0_oe, e1_out, e1_oe;
    wire unowned0, unowned1;

    wire tx_load = dest_miso && (auto_eng ? commit1 : commit0);
    wire [7:0] tx_byte = auto_eng ? byte1 : byte0;
    wire [7:0] gpio_in = {uio_in[7:3], final_level, key_valid, cs_active};

    oracle_spi_target u_spi (
        .clk(clk), .rst(rst),
        .cs_n(spi_cs_n), .sclk(spi_sclk), .mosi(spi_mosi),
        .miso(miso), .miso_oe(miso_oe), .miso_od(miso_od),
        .cs_active(cs_active), .key_valid(key_valid), .key_byte(key_byte),
        .final_level(final_level), .final_pulse(final_pulse),
        .frame_abort(frame_abort), .nbits(), .underrun(),
        .key_rise(), .decide_rise(),
        .tx_byte(tx_byte), .tx_load(tx_load),
        .decision_at(decision_at), .pend_trig()
    );

    oracle_engine u_e0 (
        .clk(clk), .rst(rst | frame_abort),
        .load_mode(load0), .run(run0),
        .host_we(host_we0), .host_addr(host_addr0), .host_wdata(host_wdata0),
        .gpio_in(gpio_in), .pin_grant(own0),
        .gpio_out(e0_out), .gpio_oe(e0_oe), .unowned_out(unowned0),
        .sat_ready(ready0),
        .prep_pulse(prep0), .prep_key(pkey0),
        .commit_pulse(cmt0), .commit_pred(cpred0),
        .arm_pulse(), .hw_trigger(1'b0),
        .abort(frame_abort), .ext_byte(key_byte),
        .halted(halted0), .fault(), .armed(armed0),
        .pc_out(), .x_out(), .y_out(), .isr_out(), .osr_out()
    );
    oracle_engine u_e1 (
        .clk(clk), .rst(rst | rst1 | rst1_pin),
        .load_mode(load1), .run(run1),
        .host_we(host_we1), .host_addr(host_addr1), .host_wdata(host_wdata1),
        .gpio_in(gpio_in), .pin_grant(~own0),
        .gpio_out(e1_out), .gpio_oe(e1_oe), .unowned_out(unowned1),
        .sat_ready(ready1),
        .prep_pulse(prep1), .prep_key(pkey1),
        .commit_pulse(cmt1), .commit_pred(cpred1),
        .arm_pulse(), .hw_trigger(1'b0),
        .abort(1'b0), .ext_byte(8'h00),
        .halted(), .fault(), .armed(),
        .pc_out(), .x_out(), .y_out(), .isr_out(), .osr_out()
    );

    oracle_unified_lookup u_look (
        .clk(clk), .rst(rst),
        .prep0(prep0), .prep_key0(pkey0),
        .fw_commit0(cmt0), .fw_pred0(cpred0), .abort0(frame_abort),
        .prep1(prep1), .prep_key1(pkey1),
        .fw_commit1(cmt1), .fw_pred1(cpred1), .abort1(1'b0),
        .auto_en(auto_en), .auto_eng(auto_eng),
        .auto_issue(issue), .auto_key(watch_key),
        .pred_en(pred_en), .pred_stb(pred_stb), .pred_bit(pred_bit),
        .ready0(ready0), .ready1(ready1),
        .rej_fw0(rej_fw0), .rej_fw1(rej_fw1), .rej_auto(rej_auto),
        .commit0(commit0), .byte0(byte0), .tag_out0(tag_out0),
        .commit1(commit1), .byte1(byte1), .tag_out1(tag_out1),
        .wr_block(cs_active),
        .sat_we(sat_we), .sat_waddr(sat_waddr), .sat_wdata(sat_wdata),
        .sat_reject(sat_reject)
    );

    wire _keep = &{1'b0, seq_mode, fast_commit, early_seq, prefetch,
                   final_pulse, rej_fw0, rej_fw1, rej_auto,
                   tag_out0, tag_out1, unowned0, unowned1, 1'b0};

    genvar gi;
    generate
        for (gi = 0; gi < 8; gi = gi + 1) begin : pad
            assign uio_oe[gi]  = own0[gi] ? e0_oe[gi] : e1_oe[gi];
            assign uio_out[gi] = own0[gi] ? e0_out[gi] : e1_out[gi];
        end
    endgenerate

    assign uo_out = {armed0, cfg_ack, cfg_err, ready0, halted0, sat_reject, miso_oe, miso};

`ifndef YOSYS
    wire [7:0] oe_owned = (own0 & e0_oe) | (~own0 & e1_oe);
    // Commit loads the shifter or stays in the commit register. It does not
    // enable a GPIO pin. Engine OUT instructions are the only pad drivers.
    always @(posedge clk) begin
        if (!rst && tx_load && !(auto_eng ? commit1 : commit0))
            $error("SPI shifter loaded without that engine's commit");
        if (!rst && uio_oe !== oe_owned)
            $error("GPIO enable left the ownership mux");
    end
`endif
endmodule

module oracle_u_watch (
    input  wire        sample_stb,
    input  wire [ 7:0] sample,
    input  wire [ 7:0] mask,
    input  wire [ 7:0] match,
    input  wire        use_match,
    output wire        issue,
    output wire [ 7:0] key
);
    assign issue = sample_stb && (!use_match || ((sample & mask) == match));
    assign key   = sample;
endmodule

module oracle_u_extract (
    input  wire        clk,
    input  wire        rst,
    input  wire        cs_n,
    input  wire        sclk,
    input  wire        mosi,
    input  wire [ 4:0] key_at,
    input  wire [ 4:0] pred_at,
    output wire        sample_stb,
    output wire [ 7:0] sample,
    output wire        pred_stb,
    output wire        pred_bit
);
    reg [1:0] cs_ff, sclk_ff, mosi_ff;
    reg       sclk_d, cs_active;
    reg [4:0] nbits;
    reg [7:0] shift;
    wire cs_sync   = cs_ff[1];
    wire sclk_sync = sclk_ff[1];
    wire mosi_sync = mosi_ff[1];
    wire sclk_rise = cs_active && sclk_sync && !sclk_d;
    wire [7:0] window = {shift[6:0], mosi_sync};
    assign sample_stb = sclk_rise && (nbits == key_at);
    assign pred_stb   = sclk_rise && (nbits == pred_at);
    assign pred_bit   = mosi_sync;
    assign sample     = window;
    always @(posedge clk) begin
        if (rst) begin
            cs_ff <= 2'b11;
            sclk_ff <= 2'b00;
            mosi_ff <= 2'b00;
            sclk_d <= 1'b0;
            cs_active <= 1'b0;
            nbits <= 5'd0;
            shift <= 8'h00;
        end else begin
            cs_ff <= {cs_ff[0], cs_n};
            sclk_ff <= {sclk_ff[0], sclk};
            mosi_ff <= {mosi_ff[0], mosi};
            sclk_d <= sclk_sync;
            if (cs_sync) begin
                cs_active <= 1'b0;
                nbits <= 5'd0;
                shift <= 8'h00;
            end else begin
                cs_active <= 1'b1;
                if (sclk_rise && nbits < 5'd24) begin
                    shift <= window;
                    nbits <= nbits + 5'd1;
                end
            end
        end
    end
endmodule

module oracle_cfg_u (
    input  wire        clk,
    input  wire        rst,
    input  wire        cfg_cs,
    input  wire        cfg_sclk,
    input  wire        cfg_mosi,
    output reg         load0, run0, load1, run1, rst1,
    output reg         host_we0, host_we1, sat_we,
    output reg  [ 7:0] host_addr0, host_addr1, sat_waddr,
    output reg  [15:0] host_wdata0, host_wdata1, sat_wdata,
    output reg         seq_mode, fast_commit, early_seq, prefetch,
    output reg  [ 4:0] decision_at, key_at, pred_at,
    output reg         pred_use_reg, use_match, dest_miso,
    output reg         auto_en, auto_eng, pred_en,
    output reg  [ 7:0] la_mask, la_match, own0,
    output reg         cfg_ack, cfg_err
);
    reg [1:0] cs_ff, sclk_ff, mosi_ff;
    reg       sclk_d, cs_d;
    reg [31:0] sh;
    reg [5:0] nbits;
    wire cs_sync = cs_ff[1];
    wire sclk_sync = sclk_ff[1];
    wire mosi_sync = mosi_ff[1];
    wire sclk_rise = cs_sync && sclk_sync && !sclk_d;
    wire cs_fall = !cs_sync && cs_d;
    always @(posedge clk) begin
        if (rst) begin
            cs_ff <= 2'b00; sclk_ff <= 2'b00; mosi_ff <= 2'b00;
            sclk_d <= 1'b0; cs_d <= 1'b0; sh <= 32'h0; nbits <= 6'd0;
            load0 <= 1'b0; run0 <= 1'b0; load1 <= 1'b0; run1 <= 1'b0; rst1 <= 1'b1;
            host_we0 <= 1'b0; host_we1 <= 1'b0; sat_we <= 1'b0;
            host_addr0 <= 8'h00; host_addr1 <= 8'h00; sat_waddr <= 8'h00;
            host_wdata0 <= 16'h0; host_wdata1 <= 16'h0; sat_wdata <= 16'h0;
            seq_mode <= 1'b0; fast_commit <= 1'b0; early_seq <= 1'b0; prefetch <= 1'b0;
            decision_at <= 5'd15; own0 <= 8'hff;
            key_at <= 5'd7; pred_at <= 5'd15; pred_use_reg <= 1'b0;
            use_match <= 1'b0; dest_miso <= 1'b1;
            auto_en <= 1'b1; auto_eng <= 1'b0; pred_en <= 1'b1;
            la_mask <= 8'h00; la_match <= 8'h00;
            cfg_ack <= 1'b0; cfg_err <= 1'b0;
        end else begin
            cs_ff <= {cs_ff[0], cfg_cs};
            sclk_ff <= {sclk_ff[0], cfg_sclk};
            mosi_ff <= {mosi_ff[0], cfg_mosi};
            sclk_d <= sclk_sync;
            cs_d <= cs_sync;
            host_we0 <= 1'b0; host_we1 <= 1'b0; sat_we <= 1'b0; cfg_ack <= 1'b0;
            if (cs_fall && nbits != 6'd0) begin
                cfg_err <= 1'b1;
                nbits <= 6'd0;
            end else if (sclk_rise) begin
                sh <= {sh[30:0], mosi_sync};
                if (nbits == 6'd31) begin
                    nbits <= 6'd0;
                    cfg_ack <= 1'b1;
                    cfg_err <= 1'b0;
                    case (sh[30:27])
                        4'h1: begin
                            host_we0 <= 1'b1;
                            host_addr0 <= sh[22:15];
                            host_wdata0 <= {sh[14:0], mosi_sync};
                        end
                        4'h2: begin
                            host_we1 <= 1'b1;
                            host_addr1 <= sh[22:15];
                            host_wdata1 <= {sh[14:0], mosi_sync};
                        end
                        4'h3: begin
                            sat_we <= 1'b1;
                            sat_waddr <= sh[22:15];
                            sat_wdata <= {sh[14:0], mosi_sync};
                        end
                        4'h4: begin
                            load0 <= mosi_sync; run0 <= sh[0];
                            load1 <= sh[1]; run1 <= sh[2]; rst1 <= sh[3];
                        end
                        4'h5: begin
                            seq_mode <= mosi_sync; fast_commit <= sh[0];
                            early_seq <= sh[1]; prefetch <= sh[2];
                            decision_at <= sh[7:3];
                        end
                        4'h6: own0 <= {sh[6:0], mosi_sync};
                        4'h7: begin
                            key_at <= {sh[3:0], mosi_sync};
                            pred_at <= sh[8:4];
                            use_match <= sh[9];
                            dest_miso <= sh[10];
                            pred_use_reg <= sh[11];
                            auto_en <= sh[12];
                            auto_eng <= sh[13];
                            pred_en <= sh[14];
                        end
                        4'h8: begin
                            la_match <= {sh[6:0], mosi_sync};
                            la_mask <= sh[14:7];
                        end
                        default: cfg_err <= 1'b1;
                    endcase
                end else
                    nbits <= nbits + 6'd1;
            end
        end
    end
endmodule

`default_nettype wire
