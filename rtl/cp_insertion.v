`timescale 1ns / 1ps

module cp_insertion #(
    parameter N       = 128,
    parameter CP_LEN  = 32,
    parameter WIDTH   = 16
)(
    input  wire                    clk,
    input  wire                    rst_n,

    // Upstream Interface
    input  wire                    in_valid,
    input  wire signed [WIDTH-1:0] in_r,
    input  wire signed [WIDTH-1:0] in_i,
    input  wire                    in_last,
    output wire                    in_ready,

    // Downstream Interface
    input  wire                    out_ready,
    output reg                     out_valid,
    output reg  signed [WIDTH-1:0] out_r,
    output reg  signed [WIDTH-1:0] out_i,
    output reg                     out_last
);

    localparam ST_WRITE   = 2'd0;
    localparam ST_SEND_CP = 2'd1;
    localparam ST_SEND    = 2'd2;

    reg [1:0] state;

    reg signed [WIDTH-1:0] ram_r [0:N-1];
    reg signed [WIDTH-1:0] ram_i [0:N-1];

    reg [$clog2(N)-1:0] wr_addr;
    reg [$clog2(N)-1:0] rd_addr;
    reg [$clog2(N):0]   tx_count;

    assign in_ready = (state == ST_WRITE);

    // Write Logic (Synchronous RAM write for BRAM inference)
    always @(posedge clk) begin
        if (state == ST_WRITE && in_valid && in_ready) begin
            ram_r[wr_addr] <= in_r;
            ram_i[wr_addr] <= in_i;
        end
    end

    // State Machine & Read Logic
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state     <= ST_WRITE;
            wr_addr   <= 0;
            rd_addr   <= 0;
            tx_count  <= 0;
            out_valid <= 1'b0;
            out_last  <= 1'b0;
            out_r     <= 0;
            out_i     <= 0;
        end else begin
            case (state)
                ST_WRITE: begin
                    // Conditionally clear flags only when downstream has accepted the last sample
                    if (out_valid && out_ready) begin
                        out_valid <= 1'b0;
                        out_last  <= 1'b0;
                    end

                    if (in_valid && in_ready) begin
                        if (wr_addr == N - 1 || in_last) begin
                            wr_addr  <= 0;
                            tx_count <= 0;
                            if (CP_LEN > 0) begin
                                state   <= ST_SEND_CP;
                                rd_addr <= N - CP_LEN;
                            end else begin
                                state   <= ST_SEND;
                                rd_addr <= 0;
                            end
                        end else begin
                            wr_addr <= wr_addr + 1'b1;
                        end
                    end
                end

                ST_SEND_CP: begin
                    if (!out_valid || out_ready) begin
                        out_valid <= 1'b1;
                        out_last  <= 1'b0;
                        out_r     <= ram_r[rd_addr];
                        out_i     <= ram_i[rd_addr];

                        if (tx_count == CP_LEN - 1) begin
                            state    <= ST_SEND;
                            rd_addr  <= 0;
                            tx_count <= 0;
                        end else begin
                            rd_addr  <= rd_addr + 1'b1;
                            tx_count <= tx_count + 1'b1;
                        end
                    end
                end

                ST_SEND: begin
                    if (!out_valid || out_ready) begin
                        out_valid <= 1'b1;
                        out_r     <= ram_r[rd_addr];
                        out_i     <= ram_i[rd_addr];

                        if (tx_count == N - 1) begin
                            out_last <= 1'b1;
                            state    <= ST_WRITE;
                            rd_addr  <= 0;
                            tx_count <= 0;
                        end else begin
                            out_last <= 1'b0;
                            rd_addr  <= rd_addr + 1'b1;
                            tx_count <= tx_count + 1'b1;
                        end
                    end
                end

                default: state <= ST_WRITE;
            endcase
        end
    end
endmodule
