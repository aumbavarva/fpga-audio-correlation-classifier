`timescale 1ns / 1ps

module score_display #(
    parameter signed [15:0] THRESHOLD   = 16'sd4293,
    parameter integer       HOLD_CYCLES = 150_000_000  // 1.5 seconds at 100 MHz
)(
    input  wire               clk,
    input  wire               reset,
    input  wire               corr_valid,
    input  wire signed [15:0] corr_score,

    output reg  [15:0]        LED
);

    // ==========================================
    // 1. 1.5-SECOND PEAK-HOLD
    // ==========================================
    reg [15:0] peak_score;
    reg [27:0] hold_cnt;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            peak_score <= 16'd0;
            hold_cnt   <= 28'd0;
        end else begin
            if (corr_valid && (corr_score > $signed(peak_score))) begin
                peak_score <= corr_score[15:0];
                hold_cnt   <= HOLD_CYCLES;
            end else if (hold_cnt > 0) begin
                hold_cnt   <= hold_cnt - 1'b1;
            end else if (corr_valid) begin
                peak_score <= corr_score[15:0];
            end
        end
    end

    // ==========================================
    // 2. LED BAR-GRAPH SCALE (500 per LED, 0 - 7500)
    // ==========================================
    always @(posedge clk or posedge reset) begin
        if (reset) begin
            LED <= 16'd0;
        end else begin
            LED[15] <= (peak_score > THRESHOLD);
            LED[0]  <= (peak_score >= 16'd500);
            LED[1]  <= (peak_score >= 16'd1000);
            LED[2]  <= (peak_score >= 16'd1500);
            LED[3]  <= (peak_score >= 16'd2000);
            LED[4]  <= (peak_score >= 16'd2500);
            LED[5]  <= (peak_score >= 16'd3000);
            LED[6]  <= (peak_score >= 16'd3500);
            LED[7]  <= (peak_score >= 16'd4000);
            LED[8]  <= (peak_score >= 16'd4500);
            LED[9]  <= (peak_score >= 16'd5000);
            LED[10] <= (peak_score >= 16'd5500);
            LED[11] <= (peak_score >= 16'd6000);
            LED[12] <= (peak_score >= 16'd6500);
            LED[13] <= (peak_score >= 16'd7000);
            LED[14] <= (peak_score >= 16'd7500);
        end
    end

endmodule