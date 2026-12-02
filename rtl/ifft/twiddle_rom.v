`timescale 1ns / 1ps

module twiddle_rom #(
    parameter N            = 128,
    parameter max_N        = 128,
    parameter ADDR_WIDTH   = 6,
    parameter TWIDDLE_FILE = "mem/twiddle_factors_128.mem"
)(
    input  wire                  clk,
    input  wire [ADDR_WIDTH-1:0] addr,
    output reg  signed [15:0]    w_r,
    output reg  signed [15:0]    w_i
);
    localparam ROM_DEPTH         = max_N / 2;
    localparam SHIFT             = $clog2(max_N / N);
    localparam MASTER_ADDR_WIDTH = $clog2(ROM_DEPTH);

    reg [31:0] rom [0:ROM_DEPTH-1];

    initial begin
        $readmemh(TWIDDLE_FILE, rom);
    end

    wire [MASTER_ADDR_WIDTH-1:0] safe_addr = addr;

    // Synchronous block required for BRAM inference
    always @(posedge clk) begin
        // Explicitly cast the part-selects to signed
        w_r <= $signed(rom[safe_addr << SHIFT][31:16]);

        // Conjugate for IFFT with signed literal guard for -1.0 (16'h8000)
        if (rom[safe_addr << SHIFT][15:0] == 16'h8000) begin
            w_i <= 16'sh7FFF;
        end else begin
            w_i <= -$signed(rom[safe_addr << SHIFT][15:0]);
        end
    end
endmodule
