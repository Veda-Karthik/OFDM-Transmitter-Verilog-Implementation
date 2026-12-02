`timescale 1ns / 1ps

module top #(
    parameter N      = 128,
    parameter STAGES = $clog2(N),
    parameter max_N  = 128,
    parameter WIDTH  = 16
)(
    input  wire               clk,
    input  wire               reset,      // active-high
    input  wire               start,      // input-valid strobe
    input  wire               out_ready,
    input  wire signed [15:0] x_in_r, x_in_i,
    output wire signed [15:0] y_out_r, y_out_i,
    output wire               out_valid,
    output wire               out_last
);
    wire signed [15:0] pipe_r [0:STAGES];
    wire signed [15:0] pipe_i [0:STAGES];
    wire               pipe_valid [0:STAGES];

    assign pipe_r[0]     = x_in_r;
    assign pipe_i[0]     = x_in_i;
    assign pipe_valid[0] = start;

    wire rst_n = ~reset;

    genvar k;
    generate
        for (k = 0; k < STAGES; k = k + 1) begin : sdf_pipeline
            sdf_stage #(.STAGE_ID(k), .STAGES(STAGES), .N(N), .max_N(max_N)) stage_inst (
                .clk(clk), .rst_n(rst_n),
                .in_valid(pipe_valid[k]),
                .x_in_r(pipe_r[k]),   .x_in_i(pipe_i[k]),
                .y_out_r(pipe_r[k+1]), .y_out_i(pipe_i[k+1]),
                .out_valid(pipe_valid[k+1])
            );
        end
    endgenerate

    bit_reversal #(.N(N), .STAGES(STAGES), .WIDTH(WIDTH)) bit_rev_inst (
        .clk(clk), .rst(reset),
        .in_valid(pipe_valid[STAGES]), .out_ready(out_ready),
        .x_r(pipe_r[STAGES]), .x_i(pipe_i[STAGES]),
        .y_r(y_out_r), .y_i(y_out_i),
        .out_valid(out_valid), .out_last(out_last)
    );
endmodule