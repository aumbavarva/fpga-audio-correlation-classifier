`timescale 1ns / 1ps

module tb_correlator_compare;

    reg                clk = 0;
    reg                reset = 1;
    reg                sample_valid = 0;
    reg  signed [15:0] sample_data = 0;

    always #5 clk = ~clk;

    wire               v_base, v_varA, v_varB;
    wire signed [15:0] s_base, s_varA, s_varB;
    wire               d_base, d_varA, d_varB;

    // 1. Final Optimized Baseline (L=256, BRAM, 1 DSP)
    correlator_single #(
        .L(256), .SHIFT(22), .THRESHOLD(16'sd4293), .MEM_FILE("template_0.mem")
    ) dut_baseline (
        .clk(clk), .reset(reset),
        .sample_valid(sample_valid), .sample_data(sample_data),
        .score_valid(v_base), .score_out(s_base), .detected(d_base)
    );

    // 2. Variant A (L=64, BRAM, 1 DSP)
    correlator_varA_64tap #(
        .L(64), .SHIFT(20), .THRESHOLD(16'sd1500), .MEM_FILE("template_0.mem")
    ) dut_varA (
        .clk(clk), .reset(reset),
        .sample_valid(sample_valid), .sample_data(sample_data),
        .score_valid(v_varA), .score_out(s_varA), .detected(d_varA)
    );

    // 3. Variant B (L=64, Shift-Register, 64 Parallel DSPs)
    correlator_varB_64dsp #(
        .L(64), .SHIFT(20), .THRESHOLD(16'sd1500), .MEM_FILE("template_0.mem")
    ) dut_varB (
        .clk(clk), .reset(reset),
        .sample_valid(sample_valid), .sample_data(sample_data),
        .score_valid(v_varB), .score_out(s_varB), .detected(d_varB)
    );

    reg signed [15:0] chirp_mem [0:255];
    reg signed [15:0] gong_mem  [0:255];
    integer n, cyc, phase; // phase 0 = chirp, phase 1 = gong

    integer c_base = 0, g_base = 0, lat_base = 0;
    integer c_varA = 0, g_varA = 0, lat_varA = 0;
    integer c_varB = 0, g_varB = 0, lat_varB = 0;

    always @(posedge clk) begin
        if (sample_valid) cyc <= 0;
        else              cyc <= cyc + 1;

        if (v_base) begin
            lat_base <= cyc;
            if (phase == 0 && s_base > c_base) c_base <= s_base;
            if (phase == 1 && s_base > g_base) g_base <= s_base;
        end
        if (v_varA) begin
            lat_varA <= cyc;
            if (phase == 0 && s_varA > c_varA) c_varA <= s_varA;
            if (phase == 1 && s_varA > g_varA) g_varA <= s_varA;
        end
        if (v_varB) begin
            lat_varB <= cyc;
            if (phase == 0 && s_varB > c_varB) c_varB <= s_varB;
            if (phase == 1 && s_varB > g_varB) g_varB <= s_varB;
        end
    end

    task send_sample(input signed [15:0] val);
        begin
            @(posedge clk);
            sample_data  <= val;
            sample_valid <= 1'b1;
            @(posedge clk);
            sample_valid <= 1'b0;
            repeat (300) @(posedge clk);
        end
    endtask

    initial begin
        $readmemh("template_0.mem", chirp_mem);
        $readmemh("gong_256.mem",   gong_mem);

        repeat (10) @(posedge clk);
        reset = 0;
        repeat (5) @(posedge clk);

        // Phase 0: Stream Target (Chirp) + 300-sample silence flush
        phase = 0;
        for (n = 0; n < 50;  n = n + 1) send_sample(16'sd0);
        for (n = 0; n < 256; n = n + 1) send_sample(chirp_mem[n]);
        for (n = 0; n < 300; n = n + 1) send_sample(16'sd0);

        // Phase 1: Stream Non-Target (Gong) + tail silence
        phase = 1;
        for (n = 0; n < 256; n = n + 1) send_sample(gong_mem[n]);
        for (n = 0; n < 50;  n = n + 1) send_sample(16'sd0);

        $display("========================================================================");
        $display("  DUAL-SOUND ARCHITECTURE COMPARISON (Chirp vs. Gong)                   ");
        $display("========================================================================");
        $display("  Variant B ( 64-tap SReg, 64 DSPs) : Chirp=%0d | Gong=%0d | Ratio=%.2fx | Lat=%0d clks",
                 c_varB, g_varB, (g_varB > 0 ? (1.0*c_varB)/g_varB : 0.0), lat_varB);
        $display("  Variant A ( 64-tap BRAM,  1 DSP ) : Chirp=%0d | Gong=%0d | Ratio=%.2fx | Lat=%0d clks",
                 c_varA, g_varA, (g_varA > 0 ? (1.0*c_varA)/g_varA : 0.0), lat_varA);
        $display("  Baseline  (256-tap BRAM,  1 DSP ) : Chirp=%0d | Gong=%0d | Ratio=%.2fx | Lat=%0d clks",
                 c_base, g_base, (g_base > 0 ? (1.0*c_base)/g_base : 0.0), lat_base);
        $display("========================================================================");
        $finish;
    end

endmodule