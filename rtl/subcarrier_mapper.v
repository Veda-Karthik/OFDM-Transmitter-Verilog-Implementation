`timescale 1ns / 1ps

module ofdm_subcarrier_mapper #(
    parameter N_FFT     = 128,
    parameter AMPLITUDE = 16'sh4000
)(
    input  wire               clk,
    input  wire               rst_n,
    input  wire               start,
    input  wire               is_sync_symbol,

    // Input Stream (From BPSK)
    input  wire               valid_in,
    input  wire signed [15:0] symbol_in,
    output wire               ready_out,

    // Output Stream (To Serial-to-Parallel Block)
    input  wire               ready_in,
    output reg  [6:0]         subcarrier_idx,
    output reg  signed [15:0] X_out,
    output reg                valid_out,
    output reg                done
);

    reg [6:0] idx;
    reg       busy;
    reg       is_sync_frame;
    reg       start_pending;
    reg       is_sync_pending;

    wire is_dc    = (idx == 7'd0);
    wire is_guard = (idx >= 7'd1 && idx <= 7'd5) || (idx >= 7'd123 && idx <= 7'd127);
    wire is_pilot = (idx == 7'd12) || (idx == 7'd24) || (idx == 7'd36) || (idx == 7'd48) ||
                    (idx == 7'd60) || (idx == 7'd68) || (idx == 7'd80) || (idx == 7'd92) || (idx == 7'd104);
    wire is_data  = !(is_dc || is_guard || is_pilot);

    // Pilot and Guard/DC values
    wire signed [15:0] fixed_value = is_pilot ? AMPLITUDE : 16'sh0000;

    // Handshake logic: Advance if downstream is ready or if there is no valid data holding
    wire advance = ready_in || ~valid_out;

    assign ready_out = busy && is_data && !is_sync_frame && advance;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            busy            <= 1'b0;
            idx             <= 7'd0;
            subcarrier_idx  <= 7'd0;
            X_out           <= 16'sd0;
            valid_out       <= 1'b0;
            done            <= 1'b0;
            is_sync_frame   <= 1'b0;
            start_pending   <= 1'b0;
            is_sync_pending <= 1'b0;
        end else begin
            // Capture a 1-clock start pulse if idle while downstream is stalling
            if (!busy && !advance && start) begin
                start_pending   <= 1'b1;
                is_sync_pending <= is_sync_symbol;
            end

            if (advance) begin
                valid_out <= 1'b0;
                done      <= 1'b0;

                if (!busy) begin
                    if (start || start_pending) begin
                        idx           <= 7'd0;
                        busy          <= 1'b1;
                        is_sync_frame <= start_pending ? is_sync_pending : is_sync_symbol;
                        start_pending <= 1'b0;
                    end
                end else if (!is_data || is_sync_frame || valid_in) begin
                    subcarrier_idx <= idx;

                    if (is_data) begin
                        if (is_sync_frame) begin
                            // Preamble: Alternating values based on LSB of subcarrier index
                            X_out <= (idx[0] == 1'b1) ? -AMPLITUDE : AMPLITUDE;
                        end else begin
                            X_out <= symbol_in;
                        end
                    end else begin
                        X_out <= fixed_value;
                    end

                    valid_out <= 1'b1;

                    if (idx == N_FFT - 1) begin
                        busy <= 1'b0;
                        done <= 1'b1;
                    end else begin
                        idx <= idx + 1'b1;
                    end
                end
            end
        end
    end

endmodule
