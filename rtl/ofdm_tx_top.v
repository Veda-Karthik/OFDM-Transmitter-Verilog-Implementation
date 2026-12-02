`timescale 1ns / 1ps
// Complete OFDM transmitter:
//  bits -> BPSK -> subcarrier mapper -> S/P -> P/S -> 128-pt IFFT -> bit-reversal -> CP insertion
module ofdm_tx_top #(
    parameter N_FFT  = 128,
    parameter CP_LEN = 32
)(
    input  wire        clk,
    input  wire        rst_n,            // active-low
    // control
    input  wire        start,            // 1-clk pulse: begin a new OFDM symbol
    input  wire        is_sync_symbol,   // 1 = preamble symbol (no input bits used)
    // payload bit stream
    input  wire        bit_valid,
    input  wire        bit_in,
    output wire        bit_ready,
    // time-domain output
    input  wire        out_ready,
    output wire        out_valid,
    output wire signed [15:0] out_r, out_i,
    output wire        out_last
);
    // ---- BPSK -> subcarrier mapper -----------------------------------------
    wire        bpsk_valid;  wire [15:0] bpsk_I, bpsk_Q;
    wire        map_ready, map_valid, map_done; wire [6:0] map_idx; wire signed [15:0] map_X;
    wire        s2p_ready, s2p_valid; wire [N_FFT*16-1:0] s2p_par;
    wire        p2s_ready;

    bpsk_mapper u_bpsk (
        .clk(clk), .rst_n(rst_n),
        .valid_in(bit_valid), .bit_in(bit_in), .ready_out(bit_ready),
        .I_out(bpsk_I), .Q_out(bpsk_Q), .valid_out(bpsk_valid), .ready_in(map_ready));

    ofdm_subcarrier_mapper #(.N_FFT(N_FFT)) u_map (
        .clk(clk), .rst_n(rst_n), .start(start), .is_sync_symbol(is_sync_symbol),
        .valid_in(bpsk_valid), .symbol_in(bpsk_I), .ready_out(map_ready),
        .ready_in(s2p_ready), .subcarrier_idx(map_idx), .X_out(map_X),
        .valid_out(map_valid), .done(map_done));

    serial_to_parallel #(.N_FFT(N_FFT), .DATA_W(16)) u_s2p (
        .clk(clk), .rst_n(rst_n),
        .idx_in(map_idx), .X_in(map_X), .valid_in(map_valid), .done_in(map_done),
        .ready_out(s2p_ready), .ready_in(p2s_ready),
        .parallel_out(s2p_par), .valid_out(s2p_valid));

    // ---- one frame in flight through IFFT + bit-reversal (no internal buffering) ----
    reg  frame_busy;
    wire ifft_valid, ifft_last, cp_in_ready;
    wire signed [15:0] ifft_r, ifft_i;
    wire p2s_valid; wire signed [15:0] p2s_r;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) frame_busy <= 1'b0;
        else if (s2p_valid && p2s_ready) frame_busy <= 1'b1;
        else if (ifft_valid && ifft_last && cp_in_ready) frame_busy <= 1'b0;
    end

    // ---- read the S/P frame out gap-free (one word per clock) -------------------
    reg  [N_FFT*16-1:0]     ser_sh;
    reg  [$clog2(N_FFT)-1:0] ser_cnt;
    reg                      ser_busy;
    assign p2s_ready = ~ser_busy & ~frame_busy;
    assign p2s_valid = ser_busy;
    assign p2s_r     = ser_sh[ser_cnt*16 +: 16];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ser_busy <= 1'b0; ser_cnt <= 0; ser_sh <= {(N_FFT*16){1'b0}};
        end else if (!ser_busy) begin
            if (s2p_valid && p2s_ready) begin ser_sh <= s2p_par; ser_busy <= 1'b1; ser_cnt <= 0; end
        end else if (ser_cnt == N_FFT-1) begin ser_busy <= 1'b0; ser_cnt <= 0; end
        else ser_cnt <= ser_cnt + 1'b1;
    end

    top #(.N(N_FFT), .STAGES($clog2(N_FFT)), .max_N(128), .WIDTH(16)) u_ifft (
        .clk(clk), .reset(~rst_n),
        .start(p2s_valid), .out_ready(cp_in_ready),
        .x_in_r(p2s_r), .x_in_i(16'sd0),
        .y_out_r(ifft_r), .y_out_i(ifft_i), .out_valid(ifft_valid), .out_last(ifft_last));

    cp_insertion #(.N(N_FFT), .CP_LEN(CP_LEN), .WIDTH(16)) u_cp (
        .clk(clk), .rst_n(rst_n),
        .in_valid(ifft_valid), .in_r(ifft_r), .in_i(ifft_i), .in_last(ifft_last),
        .in_ready(cp_in_ready), .out_ready(out_ready),
        .out_valid(out_valid), .out_r(out_r), .out_i(out_i), .out_last(out_last));
endmodule