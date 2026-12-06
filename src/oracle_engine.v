// One programmable Protocol Oracle engine. Instantiate twice later.
// Three-cycle issue: ISSUE presents PC, WAIT for the registered read, EXEC once.
// Speculative ports are pulses only; the SAT is not inside this module.

`default_nettype none

module oracle_engine (
    input  wire        clk,
    input  wire        rst,

    input  wire        load_mode,
    input  wire        run,
    input  wire        host_we,
    input  wire [ 7:0] host_addr,
    input  wire [15:0] host_wdata,

    input  wire [ 7:0] gpio_in,
    input  wire [ 7:0] pin_grant,
    output reg  [ 7:0] gpio_out,
    output reg  [ 7:0] gpio_oe,
    output reg         unowned_out,

    input  wire        sat_ready,
    output reg         prep_pulse,
    output reg  [ 7:0] prep_key,
    output reg         commit_pulse,
    output reg         commit_pred,
    output reg         arm_pulse,
    input  wire        hw_trigger,
    input  wire        abort,
    input  wire [ 7:0] ext_byte,

    output reg         halted,
    output reg         fault,
    output reg         armed,
    output reg  [ 7:0] pc_out,
    output wire [31:0] x_out,
    output wire [31:0] y_out,
    output wire [31:0] isr_out,
    output wire [31:0] osr_out
);

    localparam S_ISSUE = 2'd0;
    localparam S_WAIT  = 2'd1;
    localparam S_EXEC  = 2'd2;
    localparam S_HALT  = 2'd3;

    reg [1:0]  state;
    reg [ 7:0] pc;
    reg [31:0] x, y, isr, osr;
    reg [11:0] ctr;
    reg [ 2:0] arm_pin;
    reg        hw_trig_d;
    reg        pin_d;

    wire        fetch_en = run && !load_mode && (state == S_ISSUE);
    wire [15:0] instr;
    wire        instr_valid;

    oracle_imem u_imem (
        .clk(clk),
        .rst(rst),
        .load_mode(load_mode),
        .host_we(host_we),
        .host_addr(host_addr),
        .host_wdata(host_wdata),
        .fetch_en(fetch_en),
        .fetch_addr(pc),
        .instr(instr),
        .instr_valid(instr_valid)
    );

    assign x_out   = x;
    assign y_out   = y;
    assign isr_out = isr;
    assign osr_out = osr;

    wire [3:0] opc = instr[15:12];
    wire [3:0] a   = instr[11:8];
    wire [7:0] imm = instr[7:0];
    wire [7:0] pc_next = pc + 8'd1;
    wire [7:0] beq_tgt = pc_next + imm;

    always @(posedge clk) begin
        if (rst) begin
            state <= S_ISSUE;
            pc <= 8'h00;
            x <= 32'h0;
            y <= 32'h0;
            isr <= 32'h0;
            osr <= 32'h0;
            ctr <= 12'h0;
            gpio_out <= 8'h00;
            gpio_oe <= 8'h00;
            unowned_out <= 1'b0;
            prep_pulse <= 1'b0;
            prep_key <= 8'h00;
            commit_pulse <= 1'b0;
            commit_pred <= 1'b0;
            arm_pulse <= 1'b0;
            halted <= 1'b1;
            fault <= 1'b0;
            armed <= 1'b0;
            arm_pin <= 3'd0;
            hw_trig_d <= 1'b0;
            pin_d <= 1'b0;
            pc_out <= 8'h00;
        end else begin
            prep_pulse <= 1'b0;
            commit_pulse <= 1'b0;
            arm_pulse <= 1'b0;
            unowned_out <= 1'b0;
            hw_trig_d <= hw_trigger;
            pin_d <= gpio_in[arm_pin];
            pc_out <= pc;

            // Trigger uses the pin sampled on the previous edge (hw_final_r contract).
            // Abort drops the arm so a later READY cannot commit the old epoch.
            if (abort) begin
                armed <= 1'b0;
            end else if (armed && hw_trigger && !hw_trig_d) begin
                commit_pulse <= 1'b1;
                commit_pred <= pin_d;
                armed <= 1'b0;
            end

            if (load_mode || !run) begin
                state <= S_ISSUE;
                halted <= 1'b1;
            end else if (state == S_HALT) begin
                halted <= 1'b1;
            end else if (state == S_ISSUE) begin
                halted <= 1'b0;
                state <= S_WAIT;
            end else if (state == S_WAIT) begin
                state <= S_EXEC;
            end else if (instr_valid) begin
                case (opc)
                    4'h0: pc <= pc_next;
                    4'h1: begin
                        state <= S_HALT;
                        halted <= 1'b1;
                    end
                    4'h2: begin
                        if (a[0])
                            y <= {24'h0, imm};
                        else
                            x <= {24'h0, imm};
                        pc <= pc_next;
                    end
                    4'h3: begin
                        if (a[1:0] == 2'b00)
                            fault <= 1'b1;
                        else if (a[2]) begin
                            case (a[1:0])
                                2'd1: y[15:8]  <= imm;
                                2'd2: y[23:16] <= imm;
                                2'd3: y[31:24] <= imm;
                            endcase
                        end else begin
                            case (a[1:0])
                                2'd1: x[15:8]  <= imm;
                                2'd2: x[23:16] <= imm;
                                2'd3: x[31:24] <= imm;
                            endcase
                        end
                        pc <= pc_next;
                    end
                    4'h4: begin
                        if (gpio_in[a[2:0]] == a[3])
                            pc <= pc_next;
                    end
                    4'h5: begin
                        isr <= {isr[30:0], gpio_in[a[2:0]]};
                        pc <= pc_next;
                    end
                    4'h6: begin
                        if (!pin_grant[a[2:0]]) begin
                            fault <= 1'b1;
                            unowned_out <= 1'b1;
                        end else begin
                            gpio_oe[a[2:0]] <= 1'b1;
                            gpio_out[a[2:0]] <= osr[0];
                            osr <= {1'b0, osr[31:1]};
                        end
                        pc <= pc_next;
                    end
                    4'h7: begin
                        case (a)
                            4'd0: x <= x + y;
                            4'd1: x <= y;
                            4'd2: y <= x;
                            4'd3: x <= x ^ y;
                            4'd4: x <= x & y;
                            4'd5: osr[7:0] <= x[7:0];
                            4'd6: x[7:0] <= isr[7:0];
                            4'd7: x[7:0] <= ext_byte;
                            default: fault <= 1'b1;
                        endcase
                        pc <= pc_next;
                    end
                    4'h8: begin
                        if (x[3:0] == a)
                            pc <= beq_tgt;
                        else
                            pc <= pc_next;
                    end
                    4'h9: pc <= imm;
                    4'hA: begin
                        ctr <= {a, imm};
                        pc <= pc_next;
                    end
                    4'hB: begin
                        if (ctr != 12'h0) begin
                            ctr <= ctr - 12'd1;
                            pc <= imm;
                        end else
                            pc <= pc_next;
                    end
                    4'hC: begin
                        prep_pulse <= 1'b1;
                        prep_key <= a[0] ? x[7:0] : isr[7:0];
                        pc <= pc_next;
                    end
                    4'hD: begin
                        if (sat_ready)
                            pc <= pc_next;
                    end
                    4'hE: begin
                        commit_pulse <= 1'b1;
                        commit_pred <= a[3] ? gpio_in[a[2:0]] : x[0];
                        pc <= pc_next;
                    end
                    4'hF: begin
                        arm_pulse <= 1'b1;
                        armed <= 1'b1;
                        arm_pin <= a[2:0];
                        pc <= pc_next;
                    end
                    default: begin
                        fault <= 1'b1;
                        pc <= pc_next;
                    end
                endcase
                if (opc != 4'h1)
                    state <= S_ISSUE;
            end else
                fault <= 1'b1;
        end
    end

`ifndef SYNTHESIS
    always @(posedge clk) begin
        if (!rst && run && !load_mode && state == S_EXEC && !instr_valid) begin
            $error("oracle_engine EXEC without instr_valid");
        end
        if (!rst && load_mode && fetch_en)
            $error("oracle_engine fetch during LOAD");
    end
`endif

endmodule

`default_nettype wire