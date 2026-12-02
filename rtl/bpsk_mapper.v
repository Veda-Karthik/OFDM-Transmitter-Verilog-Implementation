`timescale 1ns / 1ps

module bpsk_mapper (
    input  wire        clk,
    input  wire        rst_n,
    
    // Input Stream (From Bit Generator)
    input  wire        valid_in,
    input  wire        bit_in,      
    output wire        ready_out,
    
    // Output Stream (To Subcarrier Mapper)
    output reg  [15:0] I_out,
    output reg  [15:0] Q_out,
    output reg         valid_out,
    input  wire        ready_in
);

    // Q1.15 Fixed-Point Constants
    localparam [15:0] BPSK_PLUS_HALF  = 16'h4000; // Approx +0.5
    localparam [15:0] BPSK_MINUS_HALF = 16'hC000; // Exact  -0.5

    // Handshake logic: We are ready if the downstream is ready, or if we have no valid data to hold
    assign ready_out = ready_in || ~valid_out;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            valid_out <= 1'b0;
            I_out     <= 16'd0;
            Q_out     <= 16'd0;
        end else if (ready_out) begin
            valid_out <= valid_in;
            
            if (valid_in) begin
                // BPSK Mapping: 1 -> +0.5, 0 -> -0.5
                I_out <= (bit_in == 1'b1) ? BPSK_PLUS_HALF : BPSK_MINUS_HALF;
                Q_out <= 16'h0000; 
            end
            else begin
                I_out <= 16'h0000; 
                Q_out <= 16'h0000;
            end
        end
    end

endmodule