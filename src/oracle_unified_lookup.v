// One SAT port and one candidate register per engine.
// Firmware PREPARE and the automatic watch are the only request sources.
// A pending request drives the SRAM the same cycle it is visible. There is
// no second queue and no second candidate buffer.
//
// Acceptance, on the cycle a source pulses:
//   idle: latch that key. If both sources pulse, keep the firmware key and
//     pulse reject on the watch.
//   not idle: pulse reject. The key already latched is unchanged.
// Ready stays 1 after commit so WRDY can observe the word. It clears on
// abort, reset, or the next accept. A second predicate does not reuse the
// candidates.
//
// A predicate that arrives before the word is stored with this request.
// The edge that returns the word selects C0 or C1 and commits. A predicate
// after ready commits on that edge.

`default_nettype none

module oracle_unified_lookup (
    input  wire        clk,
    input  wire        rst,

    input  wire        prep0,
    input  wire [ 7:0] prep_key0,
    input  wire        fw_commit0,
    input  wire        fw_pred0,
    input  wire        abort0,

    input  wire        prep1,
    input  wire [ 7:0] prep_key1,
    input  wire        fw_commit1,
    input  wire        fw_pred1,
    input  wire        abort1,

    input  wire        auto_en,
    input  wire        auto_eng,
    input  wire        auto_issue,
    input  wire [ 7:0] auto_key,

    input  wire        pred_en,
    input  wire        pred_stb,
    input  wire        pred_bit,

    output wire        ready0,
    output wire        ready1,
    output reg         rej_fw0,
    output reg         rej_fw1,
    output reg         rej_auto,

    output reg         commit0,
    output reg  [ 7:0] byte0,
    output reg  [ 1:0] tag_out0,
    output reg         commit1,
    output reg  [ 7:0] byte1,
    output reg  [ 1:0] tag_out1,

    input  wire        wr_block,
    input  wire        sat_we,
    input  wire [ 7:0] sat_waddr,
    input  wire [15:0] sat_wdata,
    output wire        sat_reject
);
    wire au0 = auto_en && !auto_eng && auto_issue;
    wire au1 = auto_en &&  auto_eng && auto_issue;

    reg        pend0, pend1;
    reg [ 7:0] key0, key1;
    reg        fly0, fly1;
    reg        seen0, seen1;
    reg        held0, held1;
    reg [ 7:0] c0a, c0b, c1a, c1b;
    reg        ph0, ph1, pr0, pr1;
    reg [ 1:0] tag0, tag1;
    reg        kill0, kill1;
    reg        wait_v, who, sat_reject_r;

    wire idle0 = !pend0 && !fly0 && !held0 && !wait_v;
    wire idle1 = !pend1 && !fly1 && !held1 && !wait_v;
    wire take0 = pred_en && pred_stb && !auto_eng;
    wire take1 = pred_en && pred_stb &&  auto_eng;
    // Port is free when no return is outstanding. Client 0 wins a tie.
    wire go0 = pend0 && !wait_v && !kill0;
    wire go1 = pend1 && !pend0 && !wait_v && !kill1;
    wire rd_en = go0 | go1;
    wire [7:0] rd_addr = go0 ? key0 : key1;
    wire rd_valid;
    wire [15:0] rd_data;
    wire wr_ok = sat_we && !wr_block && !wait_v && !rd_en;

    assign ready0 = seen0;
    assign ready1 = seen1;
    assign sat_reject = sat_reject_r | (sat_we && !wr_ok);

    forg_sat_mem u_sat (
        .clk(clk), .rst(rst),
        .wr_en(wr_ok), .wr_addr(sat_waddr), .wr_data(sat_wdata),
        .rd_req(rd_en), .rd_addr(rd_addr),
        .rd_valid(rd_valid), .rd_data(rd_data)
    );

    wire [7:0] early0 = (ph0 ? pr0 : pred_bit) ? rd_data[15:8] : rd_data[7:0];
    wire [7:0] early1 = (ph1 ? pr1 : pred_bit) ? rd_data[15:8] : rd_data[7:0];
    wire [7:0] late0 = pred_bit ? c0b : c0a;
    wire [7:0] late1 = pred_bit ? c1b : c1a;

    always @(posedge clk) begin
        if (rst) begin
            pend0 <= 0; pend1 <= 0;
            fly0 <= 0; fly1 <= 0;
            seen0 <= 0; seen1 <= 0;
            held0 <= 0; held1 <= 0;
            ph0 <= 0; ph1 <= 0;
            pr0 <= 0; pr1 <= 0;
            tag0 <= 0; tag1 <= 0;
            kill0 <= 0; kill1 <= 0;
            wait_v <= 0; who <= 0;
            c0a <= 0; c0b <= 0; c1a <= 0; c1b <= 0;
            key0 <= 0; key1 <= 0;
            rej_fw0 <= 0; rej_fw1 <= 0; rej_auto <= 0;
            commit0 <= 0; commit1 <= 0;
            byte0 <= 0; byte1 <= 0;
            tag_out0 <= 0; tag_out1 <= 0;
            sat_reject_r <= 0;
        end else begin
            rej_fw0 <= 0;
            rej_fw1 <= 0;
            rej_auto <= 0;
            commit0 <= 0;
            commit1 <= 0;
            if (sat_we && !wr_ok)
                sat_reject_r <= 1;

            // The read was presented while pend was high. This edge is the
            // SRAM capture. The word is visible on the next edge.
            if (go0) begin
                pend0 <= 0;
                fly0 <= 1;
                wait_v <= 1;
                who <= 0;
                seen0 <= 0;
                held0 <= 0;
                tag0 <= tag0 + 2'd1;
                if (take0) begin
                    ph0 <= 1;
                    pr0 <= pred_bit;
                end
            end else if (go1) begin
                pend1 <= 0;
                fly1 <= 1;
                wait_v <= 1;
                who <= 1;
                seen1 <= 0;
                held1 <= 0;
                tag1 <= tag1 + 2'd1;
                if (take1) begin
                    ph1 <= 1;
                    pr1 <= pred_bit;
                end
            end

            if (wait_v && rd_valid && !go0 && !go1) begin
                wait_v <= 0;
                if (who == 1'b0) begin
                    if (kill0 || abort0) begin
                        kill0 <= 0;
                        fly0 <= 0;
                    end else begin
                        fly0 <= 0;
                        c0a <= rd_data[7:0];
                        c0b <= rd_data[15:8];
                        seen0 <= 1;
                        if (ph0 || take0) begin
                            held0 <= 0;
                            ph0 <= 0;
                            commit0 <= 1;
                            byte0 <= early0;
                            tag_out0 <= tag0;
                        end else
                            held0 <= 1;
                    end
                end else begin
                    if (kill1 || abort1) begin
                        kill1 <= 0;
                        fly1 <= 0;
                    end else begin
                        fly1 <= 0;
                        c1a <= rd_data[7:0];
                        c1b <= rd_data[15:8];
                        seen1 <= 1;
                        if (ph1 || take1) begin
                            held1 <= 0;
                            ph1 <= 0;
                            commit1 <= 1;
                            byte1 <= early1;
                            tag_out1 <= tag1;
                        end else
                            held1 <= 1;
                    end
                end
            end

            if (abort0) begin
                pend0 <= 0;
                fly0 <= 0;
                seen0 <= 0;
                held0 <= 0;
                ph0 <= 0;
                if (go0 || fly0 || (wait_v && who == 1'b0))
                    kill0 <= 1;
            end else if (!(wait_v && rd_valid && who == 1'b0)) begin
                if (held0 && (take0 || fw_commit0)) begin
                    held0 <= 0;
                    commit0 <= 1;
                    byte0 <= (fw_commit0 && !take0) ? (fw_pred0 ? c0b : c0a) : late0;
                    tag_out0 <= tag0;
                end else if (take0 && (pend0 || fly0)) begin
                    ph0 <= 1;
                    pr0 <= pred_bit;
                end
                if (prep0 && au0) begin
                    if (idle0 && !go0) begin
                        pend0 <= 1;
                        key0 <= prep_key0;
                        rej_auto <= 1;
                        if (take0) begin ph0 <= 1; pr0 <= pred_bit; end
                    end else begin
                        rej_fw0 <= 1;
                        rej_auto <= 1;
                    end
                end else if (prep0) begin
                    if (idle0 && !go0) begin
                        pend0 <= 1;
                        key0 <= prep_key0;
                        if (take0) begin ph0 <= 1; pr0 <= pred_bit; end
                    end else
                        rej_fw0 <= 1;
                end else if (au0) begin
                    if (idle0 && !go0) begin
                        pend0 <= 1;
                        key0 <= auto_key;
                        if (take0) begin ph0 <= 1; pr0 <= pred_bit; end
                    end else
                        rej_auto <= 1;
                end
            end

            if (abort1) begin
                pend1 <= 0;
                fly1 <= 0;
                seen1 <= 0;
                held1 <= 0;
                ph1 <= 0;
                if (go1 || fly1 || (wait_v && who == 1'b1))
                    kill1 <= 1;
            end else if (!(wait_v && rd_valid && who == 1'b1)) begin
                if (held1 && (take1 || fw_commit1)) begin
                    held1 <= 0;
                    commit1 <= 1;
                    byte1 <= (fw_commit1 && !take1) ? (fw_pred1 ? c1b : c1a) : late1;
                    tag_out1 <= tag1;
                end else if (take1 && (pend1 || fly1)) begin
                    ph1 <= 1;
                    pr1 <= pred_bit;
                end
                if (prep1 && au1) begin
                    if (idle1 && !go1) begin
                        pend1 <= 1;
                        key1 <= prep_key1;
                        rej_auto <= 1;
                        if (take1) begin ph1 <= 1; pr1 <= pred_bit; end
                    end else begin
                        rej_fw1 <= 1;
                        rej_auto <= 1;
                    end
                end else if (prep1) begin
                    if (idle1 && !go1) begin
                        pend1 <= 1;
                        key1 <= prep_key1;
                        if (take1) begin ph1 <= 1; pr1 <= pred_bit; end
                    end else
                        rej_fw1 <= 1;
                end else if (au1) begin
                    if (idle1 && !go1) begin
                        pend1 <= 1;
                        key1 <= auto_key;
                        if (take1) begin ph1 <= 1; pr1 <= pred_bit; end
                    end else
                        rej_auto <= 1;
                end
            end
        end
    end

`ifndef YOSYS
    reg c0_d, c1_d, seen0_d, drop_ok;
    reg [1:0] committed_tag0, committed_tag1;
    reg have_c0, have_c1;
    always @(posedge clk) begin
        if (rst) begin
            c0_d <= 1'b0;
            c1_d <= 1'b0;
            seen0_d <= 1'b0;
            drop_ok <= 1'b0;
            have_c0 <= 1'b0;
            have_c1 <= 1'b0;
            committed_tag0 <= 2'd0;
            committed_tag1 <= 2'd0;
        end else begin
            if (go0 && go1)
                $error("both engines were granted the SAT port in one cycle");
            if (c0_d && commit0)
                $error("commit0 lasted two cycles");
            if (c1_d && commit1)
                $error("commit1 lasted two cycles");
            if (commit0 && have_c0 && tag_out0 == committed_tag0)
                $error("engine 0 reused a consumed tag");
            if (commit1 && have_c1 && tag_out1 == committed_tag1)
                $error("engine 1 reused a consumed tag");
            if (commit0) begin
                have_c0 <= 1'b1;
                committed_tag0 <= tag_out0;
            end
            if (go0)
                have_c0 <= 1'b0;
            if (commit1) begin
                have_c1 <= 1'b1;
                committed_tag1 <= tag_out1;
            end
            if (go1)
                have_c1 <= 1'b0;
            if (c0_d && held0)
                $error("held candidates survived a commit");
            if (seen0_d && !seen0 && !drop_ok)
                $error("WRDY ready cleared without accept, abort, or reset");
            c0_d <= commit0;
            c1_d <= commit1;
            seen0_d <= seen0;
            drop_ok <= go0 || abort0;
        end
    end
`endif
endmodule

`default_nettype wire
