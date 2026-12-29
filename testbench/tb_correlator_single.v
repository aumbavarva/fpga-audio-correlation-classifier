`timescale 1ns / 1ps

module tb_correlator_single;

    localparam integer L         = 256;
    localparam integer PAD       = 50;             // 50 zeros before & after template
    localparam integer SHIFT     = 22;
    localparam signed [15:0] THRESHOLD = 16'sd4293;
    localparam MEM_FILE          = "template_0.mem";

    reg                clk;
    reg                reset;
    reg                sample_valid;
    reg  signed [15:0] sample_data;

    wire               score_valid;
    wire signed [15:0] score_out;
    wire               detected;

    // Load template into testbench to use as the test input
    reg signed [15:0] tb_mem [0:L-1];
    integer n;
    integer max_score, max_idx;

    initial clk = 1'b0;
    always #5 clk = ~clk;

    correlator_single #(
        .L         (L),
        .ADDR_W    (8),
        .SHIFT     (SHIFT),
        .THRESHOLD (THRESHOLD),
        .MEM_FILE  (MEM_FILE)
    ) dut (
        .clk          (clk),
        .reset        (reset),
        .sample_valid (sample_valid),
        .sample_data  (sample_data),
        .score_valid  (score_valid),
        .score_out    (score_out),
        .detected     (detected)
    );

    // Helper task to send 1 sample and wait for the MAC result
    task send_sample(input signed [15:0] val, input integer idx);
        begin
            @(posedge clk);
            sample_data  <= val;
            sample_valid <= 1'b1;
            @(posedge clk);
            sample_valid <= 1'b0;

            @(posedge score_valid);
            #1;
            if (score_out > max_score) begin
                max_score = score_out;
                max_idx   = idx;
            end
        end
    endtask

    initial begin
        $readmemh(MEM_FILE, tb_mem);

        reset        = 1'b1;
        sample_valid = 1'b0;
        sample_data  = 16'sd0;
        max_score    = 0;
        max_idx      = 0;

        repeat (5) @(posedge clk);
        reset = 1'b0;
        repeat (2) @(posedge clk);

        // 1. Send 50 samples of silence
        for (n = 1; n <= PAD; n = n + 1)
            send_sample(16'sd0, n);

        // 2. Send the 256-sample template itself (Peak MUST occur at n = PAD + L = 306)
        for (n = 0; n < L; n = n + 1)
            send_sample(tb_mem[n], PAD + n + 1);

        // 3. Send 50 samples of trailing silence
        for (n = 1; n <= PAD; n = n + 1)
            send_sample(16'sd0, PAD + L + n);

        $display("\n==========================================");
        $display("  SELF-CONTAINED AUTOCORRELATION TEST");
        $display("==========================================");
        $display("Peak Score : %0d (Threshold = %0d)", max_score, THRESHOLD);
        $display("Peak Index : %0d (Expected  = %0d)", max_idx, PAD + L);
        $display("Detected?  : %s", (max_score > THRESHOLD) ? "YES (PASS)" : "NO (FAIL)");
        $display("==========================================\n");
        $finish;
    end

endmodule