`timescale 1ns / 1ps

module sdf_stage #(
    parameter STAGE_ID = 0,
    parameter N        = 128,
    parameter STAGES   = 7,
    parameter DELAY    = N >> (STAGE_ID+1),
    parameter max_N    = 128
)(
    input  wire               clk,
    input  wire               rst_n,
    input  wire               in_valid,
    input  wire signed [15:0] x_in_r, x_in_i,
    output reg  signed [15:0] y_out_r, y_out_i,
    output wire               out_valid
);
    localparam LAT = DELAY + 2;

    // ---------------- control counters / valid pipeline ----------------------
    reg [STAGES-1:0] cnt_in;     // index of sample entering the stage
    reg [STAGES-1:0] cnt_out;    // index of sample leaving the add/sub section
    reg [LAT-1:0]    v_sh;

    wire v_mid = v_sh[DELAY-1];  // in_valid delayed by DELAY (aligned with 'pre')

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cnt_in  <= {STAGES{1'b0}};
            cnt_out <= {STAGES{1'b0}};
            v_sh    <= {LAT{1'b0}};
        end else begin
            v_sh <= {v_sh[LAT-2:0], in_valid};
            if (in_valid) cnt_in  <= cnt_in  + 1'b1;
            if (v_mid)    cnt_out <= cnt_out + 1'b1;
        end
    end
    assign out_valid = v_sh[LAT-1];

    wire sel  = cnt_in [STAGES-1-STAGE_ID];  // 1 = butterfly half of the block
    wire osel = cnt_out[STAGES-1-STAGE_ID];  // 1 = this output is a (diff) needing twiddle

    wire [STAGES-1:0] tw_full = cnt_out << STAGE_ID;
    wire [STAGES-2:0] tw_addr = tw_full[STAGES-2:0];


    wire signed [15:0] sr_out_r, sr_out_i, sr_in_r, sr_in_i;
    wire signed [15:0] sum_r, sum_i, diff_r, diff_i;

    delay_line #(.DEPTH(DELAY)) dl (
        .clk(clk), .rst_n(rst_n),
        .in_r(sr_in_r),   .in_i(sr_in_i),
        .out_r(sr_out_r), .out_i(sr_out_i)
    );

    Butterfly bf (
        .x0_r(sr_out_r), .x0_i(sr_out_i),
        .x1_r(x_in_r),   .x1_i(x_in_i),
        .sum_r(sum_r), .sum_i(sum_i), .diff_r(diff_r), .diff_i(diff_i)
    );

    assign sr_in_r = sel ? diff_r : x_in_r;
    assign sr_in_i = sel ? diff_i : x_in_i;

    wire signed [15:0] pre_r = sel ? sum_r : sr_out_r;
    wire signed [15:0] pre_i = sel ? sum_i : sr_out_i;

    
    wire signed [15:0] w_r, w_i;
    twiddle_rom #(.N(N), .ADDR_WIDTH(STAGES-1), .max_N(max_N)) rom_inst (
        .clk(clk), .addr(tw_addr), .w_r(w_r), .w_i(w_i)
    );

    // align data with ROM output (both one clock behind 'pre'/'tw_addr')
    reg signed [15:0] pre_r_d, pre_i_d;
    reg               osel_d;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            pre_r_d <= 16'sd0; pre_i_d <= 16'sd0; osel_d <= 1'b0;
        end else begin
            pre_r_d <= pre_r;  pre_i_d <= pre_i;  osel_d <= osel;
        end
    end

    // ---------------- complex multiply (Q1.15), rounded + saturated ----------
    wire signed [31:0] p_rr = pre_r_d * w_r;
    wire signed [31:0] p_ii = pre_i_d * w_i;
    wire signed [31:0] p_ri = pre_r_d * w_i;
    wire signed [31:0] p_ir = pre_i_d * w_r;
    wire signed [31:0] mul_r_round = (p_rr - p_ii) + 32'sh00004000;
    wire signed [31:0] mul_i_round = (p_ri + p_ir) + 32'sh00004000;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            y_out_r <= 16'sd0; y_out_i <= 16'sd0;
        end else if (osel_d) begin
            y_out_r <= (mul_r_round[31] != mul_r_round[30]) ?
                       (mul_r_round[31] ? 16'sh8000 : 16'sh7FFF) : mul_r_round[30:15];
            y_out_i <= (mul_i_round[31] != mul_i_round[30]) ?
                       (mul_i_round[31] ? 16'sh8000 : 16'sh7FFF) : mul_i_round[30:15];
        end else begin
            y_out_r <= pre_r_d;
            y_out_i <= pre_i_d;
        end
    end
endmodule