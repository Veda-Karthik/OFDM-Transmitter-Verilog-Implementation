`timescale 1ns / 1ps

module Butterfly (
    input  wire signed [15:0] x0_r, x0_i,   // older sample  (from delay line)
    input  wire signed [15:0] x1_r, x1_i,   // newer sample  (from input)
    output wire signed [15:0] sum_r, sum_i,
    output wire signed [15:0] diff_r, diff_i
);
    wire signed [16:0] s_r = x0_r + x1_r;
    wire signed [16:0] s_i = x0_i + x1_i;
    wire signed [16:0] d_r = x0_r - x1_r;
    wire signed [16:0] d_i = x0_i - x1_i;

    // round-half-up divide by 2 (17-bit math, so no overflow)
    wire signed [16:0] s_r_h = (s_r + 17'sd1) >>> 1;
    wire signed [16:0] s_i_h = (s_i + 17'sd1) >>> 1;
    wire signed [16:0] d_r_h = (d_r + 17'sd1) >>> 1;
    wire signed [16:0] d_i_h = (d_i + 17'sd1) >>> 1;

    assign sum_r  = s_r_h[15:0];
    assign sum_i  = s_i_h[15:0];
    assign diff_r = d_r_h[15:0];
    assign diff_i = d_i_h[15:0];
endmodule