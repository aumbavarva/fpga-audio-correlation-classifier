`timescale 1ns / 1ps

module telemetry_uart_tx_10b #(
    parameter integer CLKS_PER_BIT = 109   // 100 MHz / 921,600 baud
)(
    input  wire               clk,
    input  wire               reset,
    input  wire               tx_start,    // Connect to correlator_4ch.score_valid
    input  wire signed [15:0] score_0,
    input  wire signed [15:0] score_1,
    input  wire signed [15:0] score_2,
    input  wire signed [15:0] score_3,
    input  wire [3:0]         detected,
    input  wire [1:0]         winner_id,
    input  wire               any_detected,

    output reg                tx_serial,
    output reg                tx_busy
);

    reg [7:0]  pkt [0:9];
    reg [3:0]  byte_idx;
    reg [3:0]  bit_idx;       // 0=start, 1..8=data, 9=stop
    reg [15:0] clk_cnt;
    reg [9:0]  shift_frame;   // {stop(1), data[7:0], start(0)}

    always @(posedge clk) begin
        if (reset) begin
            tx_serial   <= 1'b1;
            tx_busy     <= 1'b0;
            byte_idx    <= 4'd0;
            bit_idx     <= 4'd0;
            clk_cnt     <= 16'd0;
            shift_frame <= 10'h3FF;
        end else begin
            if (!tx_busy) begin
                tx_serial <= 1'b1;
                if (tx_start) begin
                    // Latch 10-byte telemetry packet
                    pkt[0] <= 8'hAA;                                                 // Sync header
                    pkt[1] <= {1'b0, any_detected, winner_id[1:0], detected[3:0]};   // Flags
                    pkt[2] <= score_0[7:0];   pkt[3] <= score_0[15:8];
                    pkt[4] <= score_1[7:0];   pkt[5] <= score_1[15:8];
                    pkt[6] <= score_2[7:0];   pkt[7] <= score_2[15:8];
                    pkt[8] <= score_3[7:0];   pkt[9] <= score_3[15:8];

                    // Load Byte 0 immediately into UART frame
                    shift_frame <= {1'b1, 8'hAA, 1'b0};
                    byte_idx    <= 4'd0;
                    bit_idx     <= 4'd0;
                    clk_cnt     <= 16'd0;
                    tx_busy     <= 1'b1;
                end
            end else begin
                tx_serial <= shift_frame[0];

                if (clk_cnt < CLKS_PER_BIT - 1) begin
                    clk_cnt <= clk_cnt + 1'b1;
                end else begin
                    clk_cnt <= 16'd0;
                    if (bit_idx < 4'd9) begin
                        bit_idx     <= bit_idx + 1'b1;
                        shift_frame <= {1'b1, shift_frame[9:1]};
                    end else begin
                        // Finished current byte
                        bit_idx <= 4'd0;
                        if (byte_idx < 4'd9) begin
                            byte_idx    <= byte_idx + 1'b1;
                            shift_frame <= {1'b1, pkt[byte_idx + 1'b1], 1'b0};
                        end else begin
                            tx_busy <= 1'b0;
                        end
                    end
                end
            end
        end
    end

endmodule