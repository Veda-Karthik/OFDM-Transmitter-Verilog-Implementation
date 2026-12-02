`timescale 1ns / 1ps

module serial_to_parallel #(
    parameter N_FFT  = 128,
    parameter DATA_W = 16
)(
    input  wire                           clk,
    input  wire                           rst_n,     

    // Inputs from Subcarrier Mapper
    input  wire [6:0]                     idx_in,     
    input  wire signed [DATA_W-1:0]       X_in,       
    input  wire                           valid_in,   
    input  wire                           done_in,    
    output wire                           ready_out,  // Feedback to subcarrier mapper
    // Parallel Output to IFFT
    input  wire                           ready_in,   
    output reg  [(N_FFT*DATA_W)-1:0]      parallel_out,
    output reg                            valid_out
);

    reg [(N_FFT*DATA_W)-1:0] buffer;

    //  We can advance if the downstream IFFT is ready, 
    // or if we aren't currently holding a valid parallel symbol
    wire advance = ready_in || ~valid_out;
    
    // Pass feedback to the mapper
    assign ready_out = advance;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin 
            valid_out    <= 1'b0;
            parallel_out <= {(N_FFT*DATA_W){1'b0}};
            buffer       <= {(N_FFT*DATA_W){1'b0}};
        end else if (advance) begin
            valid_out <= 1'b0;

            //Capture incoming serial data directly into the buffer
            if (valid_in) begin
                buffer[idx_in * DATA_W +: DATA_W] <= X_in;
            end

            // Output the parallel bus when done pulses
            if (done_in) begin
                parallel_out <= buffer;
            
                if (valid_in) begin
                    parallel_out[idx_in * DATA_W +: DATA_W] <= X_in;
                end
                
                valid_out <= 1'b1;
            end
        end
    end

endmodule