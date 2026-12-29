`timescale 1ns / 1ps

module correlator_varB_64dsp #(
    parameter integer       L         = 64,
    parameter integer       SHIFT     = 20,          // Matches Variant A (64-tap scaling)
    parameter signed [15:0] THRESHOLD = 16'sd1500,   // Recalibrated for L = 64
    parameter               MEM_FILE  = "template_0.mem"
)(
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_valid,
    input  wire signed [15:0] sample_data,

    output reg                score_valid,
    output reg  signed [15:0] score_out,
    output reg                detected
);

    // 64-Tap Template ROM & 64-Stage Flip-Flop Shift Register
    reg signed [15:0] template_rom [0:L-1];
    reg signed [15:0] shift_reg    [0:L-1];

    initial begin
        $readmemh(MEM_FILE, template_rom, 0, L-1);
    end

    integer i, p;

    // 1. 64-Stage Shift Register (shift_reg[0] = newest, shift_reg[63] = oldest)
    always @(posedge clk) begin
        if (reset) begin
            for (i = 0; i < L; i = i + 1)
                shift_reg[i] <= 16'sd0;
        end else if (sample_valid) begin
            for (i = L - 1; i > 0; i = i - 1)
                shift_reg[i] <= shift_reg[i - 1];
            shift_reg[0] <= sample_data;
        end
    end

    // 2. 64 Parallel Multipliers (64 DSP48E1s) + 6-Stage Pipelined Adder Tree
    reg [7:0]         pipe_valid;
    reg signed [31:0] prod [0:63];
    reg signed [32:0] s1   [0:31];
    reg signed [33:0] s2   [0:15];
    reg signed [34:0] s3   [0:7];
    reg signed [35:0] s4   [0:3];
    reg signed [36:0] s5   [0:1];
    reg signed [47:0] total_acc;

    wire signed [47:0] abs_acc     = (total_acc < 0) ? -total_acc : total_acc;
    wire signed [47:0] shifted_acc = abs_acc >>> SHIFT;
    wire signed [15:0] sat_score   = (shifted_acc > 48'sd32767) ? 16'sd32767 : shifted_acc[15:0];

    always @(posedge clk) begin
        if (reset) begin
            pipe_valid  <= 8'd0;
            total_acc   <= 48'sd0;
            score_valid <= 1'b0;
            score_out   <= 16'sd0;
            detected    <= 1'b0;
        end else begin
            pipe_valid  <= {pipe_valid[6:0], sample_valid};
            score_valid <= 1'b0;

            // Stage 1: All 64 taps multiplied in parallel in 1 clock cycle
            for (p = 0; p < 64; p = p + 1)
                prod[p] <= shift_reg[(L - 1) - p] * template_rom[p];

            // Stages 2-7: 6-Stage Pipelined Binary Adder Tree (meets 100 MHz timing)
            for (p = 0; p < 32; p = p + 1) s1[p] <= prod[2*p] + prod[2*p + 1];
            for (p = 0; p < 16; p = p + 1) s2[p] <= s1[2*p]   + s1[2*p + 1];
            for (p = 0; p < 8;  p = p + 1) s3[p] <= s2[2*p]   + s2[2*p + 1];
            for (p = 0; p < 4;  p = p + 1) s4[p] <= s3[2*p]   + s3[2*p + 1];
            for (p = 0; p < 2;  p = p + 1) s5[p] <= s4[2*p]   + s4[2*p + 1];
            total_acc <= s5[0] + s5[1];

            // Stage 8: Magnitude, Shift, Saturate & Threshold
            if (pipe_valid[7]) begin
                score_out   <= sat_score;
                detected    <= (sat_score > THRESHOLD);
                score_valid <= 1'b1;
            end
        end
    end

endmodule