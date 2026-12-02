`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// MANUAL-INSPECTION testbench for the OFDM transmitter.
//
//  * YOU choose the input bits (edit USER_BITS below).
//  * It prints readable tables so you can check by eye:
//      TABLE 1  input bits -> subcarrier values produced by the DUT (vs expected)
//      TABLE 2  all 160 output samples (32 CP + 128 symbol): DUT vs ideal IFFT
//      TABLE 3  bits recovered from the output (receiver-side DFT) vs bits sent
//  * Also writes  input_bits.txt  and  output_samples.txt  (open them in VS Code).
//
// Frame 0 = sync symbol (sent first, as the protocol requires), frame 1 = YOUR data.
//////////////////////////////////////////////////////////////////////////////////
module tb_ofdm_tx_manual;

    parameter N_FFT     = 128;
    parameter CP_LEN    = 32;
    parameter FRAME_LEN = N_FFT + CP_LEN;
    parameter PI        = 3.14159265358979323846;

    // =========================== EDIT HERE ====================================
    // 108 data bits (one per data subcarrier). Bit 0 is the LEFTMOST binary digit.
    // Example below = hex A5A5... ; try 108'h0 (all zeros), or ~108'h0 (all ones).
    localparam NBITS = 108;
    reg [0:NBITS-1] USER_BITS = 108'hA5A5A5A5A5A5A5A5A5A5A5A5A5A;
    // ==========================================================================

    reg  clk = 0, rst_n = 0, start = 0, is_sync = 0;
    reg  bit_valid = 0, bit_in = 0;
    wire bit_ready, out_valid, out_last;
    wire signed [15:0] out_r, out_i;
    reg  out_ready = 1;

    ofdm_tx_top #(.N_FFT(N_FFT), .CP_LEN(CP_LEN)) dut (
        .clk(clk), .rst_n(rst_n), .start(start), .is_sync_symbol(is_sync),
        .bit_valid(bit_valid), .bit_in(bit_in), .bit_ready(bit_ready),
        .out_ready(out_ready), .out_valid(out_valid),
        .out_r(out_r), .out_i(out_i), .out_last(out_last));

    always #5 clk = ~clk;

    initial begin $dumpfile("wave_manual.vcd"); $dumpvars(0, tb_ofdm_tx_manual); end

    // subcarrier plan: 0 = data, 1 = pilot, 2 = null (DC / guard)
    function integer sc_type(input integer k);
        begin
            if (k == 0 || (k >= 1 && k <= 5) || (k >= 123 && k <= 127)) sc_type = 2;
            else if (k==12||k==24||k==36||k==48||k==60||k==68||k==80||k==92||k==104) sc_type = 1;
            else sc_type = 0;
        end
    endfunction

    // ------------------------------------------------------------- stimulus
    task send_bit(input b);
        begin
            bit_valid <= 1'b1; bit_in <= b;
            @(posedge clk);
            while (!bit_ready) @(posedge clk);
            bit_valid <= 1'b0;
        end
    endtask

    task send_frame(input integer fr);
        integer i;
        begin
            is_sync <= (fr == 0);
            start   <= 1'b1;
            @(posedge clk);
            while (!dut.u_map.busy) @(posedge clk);
            start   <= 1'b0;
            if (fr != 0) for (i = 0; i < NBITS; i = i + 1) send_bit(USER_BITS[i]);
            while (dut.u_map.busy) @(posedge clk);
        end
    endtask

    integer frames_rx = 0, xfer_n = 0;

    initial begin : main
        integer fr, t;
        repeat (6) @(posedge clk);
        rst_n <= 1'b1;
        repeat (4) @(posedge clk);
        for (fr = 0; fr < 2; fr = fr + 1) send_frame(fr);
        for (t = 0; t < 20000 && frames_rx < 2; t = t + 1) @(posedge clk);
        repeat (20) @(posedge clk);
        if (frames_rx < 2) $display("\n*** TIMEOUT: only %0d frame(s) received ***", frames_rx);
        $finish;
    end

    initial begin #(10*100000); $display("*** WATCHDOG TIMEOUT ***"); $finish; end

    // ------------------------------- TABLE 1: mapper output (inside the DUT)
    // captured when the serial-to-parallel frame is handed to the IFFT
    real Xexp [0:N_FFT-1];
    integer kk0, di0;
    task print_mapper_table(input integer frame);
        integer k, d, errs; integer xv; real xf, ex; integer fd; reg b;
        begin
            errs = 0; d = 0;
            fd = $fopen("input_bits.txt", "w");
            $fdisplay(fd, "subcarrier  type   bit  X_dut(Q1.15)  X_dut  X_expected");
            $display("\n================ TABLE 1: INPUT BITS -> SUBCARRIER VALUES (DUT mapper output) ================");
            $display("  k  | type  | bit | X_dut (Q1.15 int) | X_dut (/32768) | X_expected | match");
            $display("-----+-------+-----+-------------------+----------------+------------+------");
            for (k = 0; k < N_FFT; k = k + 1) begin
                xv = $signed(dut.s2p_par[k*16 +: 16]);
                xf = xv / 32768.0;
                case (sc_type(k))
                    2: begin ex = 0.0; end
                    1: begin ex = 0.5; end
                    default: begin
                        b  = USER_BITS[d];
                        ex = b ? 0.5 : -0.5;
                    end
                endcase
                if ((xf - ex) > 0.001 || (ex - xf) > 0.001) errs = errs + 1;
                if (sc_type(k) == 0) begin
                    $display(" %3d | data  |  %0d  | %17d | %14.4f | %10.4f | %s", k, b, xv, xf, ex,
                             (((xf-ex) > 0.001) || ((ex-xf) > 0.001)) ? "ERR" : "ok");
                    $fdisplay(fd, "%3d  data  %0d  %6d  %8.4f  %8.4f", k, b, xv, xf, ex);
                    d = d + 1;
                end else begin
                    $display(" %3d | %-5s |  -  | %17d | %14.4f | %10.4f | %s", k,
                             (sc_type(k)==1) ? "pilot" : "null", xv, xf, ex,
                             (((xf-ex) > 0.001) || ((ex-xf) > 0.001)) ? "ERR" : "ok");
                    $fdisplay(fd, "%3d  %-5s  -  %6d  %8.4f  %8.4f", k, (sc_type(k)==1) ? "pilot" : "null", xv, xf, ex);
                end
            end
            $display("Table 1 result: %0d subcarrier mismatch(es)  [%0d data, 9 pilots, 11 null]", errs, d);
            $fclose(fd);
        end
    endtask

    always @(posedge clk) if (rst_n && dut.s2p_valid && dut.p2s_ready) begin
        if (xfer_n == 1) print_mapper_table(xfer_n);
        else $display("[info] frame %0d (sync symbol) handed to IFFT", xfer_n);
        xfer_n = xfer_n + 1;
    end

    // --------------------------------------------------- output monitor
    reg signed [15:0] rxr [0:FRAME_LEN-1];
    reg signed [15:0] rxi [0:FRAME_LEN-1];
    integer rx_n = 0;

    always @(posedge clk) if (rst_n && out_valid && out_ready) begin
        if (rx_n < FRAME_LEN) begin rxr[rx_n] = out_r; rxi[rx_n] = out_i; end
        rx_n = rx_n + 1;
        if (out_last) begin
            if (frames_rx == 1) report_output;
            else $display("[info] frame %0d (sync symbol) received: %0d samples", frames_rx, rx_n);
            frames_rx = frames_rx + 1;
            rx_n = 0;
        end
    end

    // ------------------------------------- TABLE 2 and TABLE 3
    task report_output;
        integer n, k, d, fd, biterr, nbad; real ang, sr, si, er, ei, e, maxe, xr_hat, xi_hat;
        real refr, refi; reg b; reg rec;
        begin
            // build ideal frequency-domain vector from the USER bits
            d = 0;
            for (k = 0; k < N_FFT; k = k + 1)
                case (sc_type(k))
                    2: Xexp[k] = 0.0;
                    1: Xexp[k] = 0.5;
                    default: begin Xexp[k] = USER_BITS[d] ? 0.5 : -0.5; d = d + 1; end
                endcase

            fd = $fopen("output_samples.txt", "w");
            $fdisplay(fd, "idx  part  real  imag  (signed 16-bit, Q1.15)  | ideal_real ideal_imag");
            $display("\n================ TABLE 2: OUTPUT SAMPLES (%0d total = %0d CP + %0d symbol) ================", rx_n, CP_LEN, N_FFT);
            $display(" idx | part   | DUT real | DUT imag |  hex re/im  | ideal real | ideal imag | err(LSB)");
            $display("-----+--------+----------+----------+-------------+------------+------------+---------");
            maxe = 0.0; nbad = 0;
            for (n = 0; n < FRAME_LEN; n = n + 1) begin
                // sample n of the transmitted frame = symbol sample (n - CP_LEN) mod N_FFT
                sr = 0.0; si = 0.0;
                for (k = 0; k < N_FFT; k = k + 1) begin
                    ang = 2.0*PI*k*((n - CP_LEN + N_FFT) % N_FFT)/N_FFT;
                    sr = sr + Xexp[k]*$cos(ang);
                    si = si + Xexp[k]*$sin(ang);
                end
                refr = sr/N_FFT*32768.0;  refi = si/N_FFT*32768.0;
                er = rxr[n] - refr; ei = rxi[n] - refi;
                e = (er < 0 ? -er : er); if ((ei < 0 ? -ei : ei) > e) e = (ei < 0 ? -ei : ei);
                if (e > maxe) maxe = e;
                if (e > 4.0) nbad = nbad + 1;
                $display(" %3d | %-6s | %8d | %8d |  %04h %04h | %10.1f | %10.1f | %6.2f%s", n,
                         (n < CP_LEN) ? "CP" : "symbol", rxr[n], rxi[n], rxr[n], rxi[n], refr, refi, e,
                         (e > 4.0) ? "  <-- ERR" : "");
                $fdisplay(fd, "%3d  %-6s  %6d  %6d  | %9.1f %9.1f", n, (n < CP_LEN) ? "CP" : "symbol", rxr[n], rxi[n], refr, refi);
            end
            $fclose(fd);
            $display("Table 2 result: max error = %0.2f LSB, samples out of tolerance (>4 LSB) = %0d", maxe, nbad);
            begin : cpchk
                integer cperr; cperr = 0;
                for (n = 0; n < CP_LEN; n = n + 1)
                    if (rxr[n] !== rxr[N_FFT+n] || rxi[n] !== rxi[N_FFT+n]) cperr = cperr + 1;
                $display("Cyclic prefix check: first %0d samples == last %0d samples ->  %s", CP_LEN, CP_LEN, cperr ? "FAIL" : "OK");
            end

            // receiver: forward DFT of the 128 samples after the CP, then hard decision on BPSK
            $display("\n================ TABLE 3: BITS RECOVERED FROM THE OUTPUT (receiver-side DFT) ================");
            $display(" bit# | subcarrier | sent | recovered | recovered value | result");
            $display("------+------------+------+-----------+-----------------+-------");
            biterr = 0; d = 0;
            for (k = 0; k < N_FFT; k = k + 1) begin
                xr_hat = 0.0; xi_hat = 0.0;
                for (n = 0; n < N_FFT; n = n + 1) begin
                    ang = 2.0*PI*k*n/N_FFT;
                    xr_hat = xr_hat + rxr[CP_LEN+n]*$cos(ang) + rxi[CP_LEN+n]*$sin(ang);
                    xi_hat = xi_hat + rxi[CP_LEN+n]*$cos(ang) - rxr[CP_LEN+n]*$sin(ang);
                end
                xr_hat = xr_hat/32768.0;
                if (sc_type(k) == 0) begin
                    b = USER_BITS[d]; rec = (xr_hat > 0.0);
                    if (b !== rec) biterr = biterr + 1;
                    $display(" %4d |    %3d     |  %0d   |     %0d     | %15.4f | %s", d, k, b, rec, xr_hat, (b === rec) ? "ok" : "BIT ERROR");
                    d = d + 1;
                end
            end
            $display("Table 3 result: %0d bit error(s) out of %0d bits", biterr, NBITS);

            $display("\n=================================================================");
            if (biterr == 0 && nbad == 0)
                $display("   [PASS] transmitted data matches input  (see input_bits.txt / output_samples.txt)");
            else
                $display("   [FAIL] biterr=%0d  bad_samples=%0d", biterr, nbad);
            $display("=================================================================\n");
        end
    endtask
endmodule