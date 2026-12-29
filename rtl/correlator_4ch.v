`timescale 1ns / 1ps

module correlator_4ch #(
    parameter integer       L        = 256,
    parameter integer       ADDR_W   = 8,
    parameter integer       SHIFT    = 22,

    parameter signed [15:0] THRESH_0 = 16'sd2533, // horn
    parameter signed [15:0] THRESH_1 = 16'sd2117, // chirp
    parameter signed [15:0] THRESH_2 = 16'sd2972, // siren
    parameter signed [15:0] THRESH_3 = 16'sd3042, // buzzer

    parameter               MEM_0    = "template_0_horn.mem",
    parameter               MEM_1    = "template_1_chirp.mem",
    parameter               MEM_2    = "template_2_siren.mem",
    parameter               MEM_3    = "template_3_buzzer.mem"
)(
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_valid,
    input  wire signed [15:0] sample_data,

    output reg                score_valid,
    output wire signed [15:0] score_0,
    output wire signed [15:0] score_1,
    output wire signed [15:0] score_2,
    output wire signed [15:0] score_3,
    output wire [3:0]         detected,

    output reg  [1:0]         winner_id,
    output reg  signed [15:0] winner_score,
    output reg                any_detected
);

    wire v0, v1, v2, v3;

    // ---------------------------------------------------------
    // 1. Four Parallel Instances of Verified correlator_single
    // ---------------------------------------------------------
    correlator_single #(
        .L(L), .ADDR_W(ADDR_W), .SHIFT(SHIFT),
        .THRESHOLD(THRESH_0), .MEM_FILE(MEM_0)
    ) ch0_horn (
        .clk(clk), .reset(reset),
        .sample_valid(sample_valid), .sample_data(sample_data),
        .score_valid(v0), .score_out(score_0), .detected(detected[0])
    );

    correlator_single #(
        .L(L), .ADDR_W(ADDR_W), .SHIFT(SHIFT),
        .THRESHOLD(THRESH_1), .MEM_FILE(MEM_1)
    ) ch1_chirp (
        .clk(clk), .reset(reset),
        .sample_valid(sample_valid), .sample_data(sample_data),
        .score_valid(v1), .score_out(score_1), .detected(detected[1])
    );

    correlator_single #(
        .L(L), .ADDR_W(ADDR_W), .SHIFT(SHIFT),
        .THRESHOLD(THRESH_2), .MEM_FILE(MEM_2)
    ) ch2_siren (
        .clk(clk), .reset(reset),
        .sample_valid(sample_valid), .sample_data(sample_data),
        .score_valid(v2), .score_out(score_2), .detected(detected[2])
    );

    correlator_single #(
        .L(L), .ADDR_W(ADDR_W), .SHIFT(SHIFT),
        .THRESHOLD(THRESH_3), .MEM_FILE(MEM_3)
    ) ch3_buzzer (
        .clk(clk), .reset(reset),
        .sample_valid(sample_valid), .sample_data(sample_data),
        .score_valid(v3), .score_out(score_3), .detected(detected[3])
    );

    // ---------------------------------------------------------
    // 2. 1-Cycle Pipelined Argmax Winner Classifier
    //    (All 4 channels finish on the exact same clock cycle: v0)
    // ---------------------------------------------------------
    wire               win01_is_1 = (score_1 > score_0);
    wire signed [15:0] max_01     = win01_is_1 ? score_1 : score_0;
    wire [1:0]         id_01      = win01_is_1 ? 2'd1    : 2'd0;

    wire               win23_is_3 = (score_3 > score_2);
    wire signed [15:0] max_23     = win23_is_3 ? score_3 : score_2;
    wire [1:0]         id_23      = win23_is_3 ? 2'd3    : 2'd2;

    always @(posedge clk) begin
        if (reset) begin
            score_valid  <= 1'b0;
            winner_id    <= 2'd0;
            winner_score <= 16'sd0;
            any_detected <= 1'b0;
        end else begin
            score_valid <= v0;
            if (v0) begin
                if (max_23 > max_01) begin
                    winner_id    <= id_23;
                    winner_score <= max_23;
                    any_detected <= (id_23 == 2'd3) ? detected[3] : detected[2];
                end else begin
                    winner_id    <= id_01;
                    winner_score <= max_01;
                    any_detected <= (id_01 == 2'd1) ? detected[1] : detected[0];
                end
            end
        end
    end

endmodule