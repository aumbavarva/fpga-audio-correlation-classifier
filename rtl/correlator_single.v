`timescale 1ns / 1ps

module correlator_single #(
    parameter integer L               = 256,
    parameter integer ADDR_W          = 8,               // $clog2(L)
    parameter integer SHIFT           = 22,              // Matches MATLAB bitshift(acc, -22)
    parameter signed [15:0] THRESHOLD = 16'sd4293,       // From MATLAB verification
    parameter MEM_FILE                = "template_0.mem"
)(
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_valid,
    input  wire signed [15:0] sample_data,

    output reg                score_valid,
    output reg  signed [15:0] score_out,                 // Scaled 16-bit |score| for UART TX
    output reg                detected                   // High when score_out > THRESHOLD
);

    // 1. Force Block RAM inference (Sample Buffer & Template ROM)
    (* ram_style = "block" *) reg signed [15:0] sample_buf   [0:L-1];
    (* rom_style = "block" *) reg signed [15:0] template_rom [0:L-1];

    initial begin
        $readmemh(MEM_FILE, template_rom);
    end

    reg [ADDR_W-1:0]  wr_ptr;
    reg [ADDR_W-1:0]  k_cnt;
    reg               mac_active;
    reg               mac_active_d1;
    reg               mac_last;
    reg               mac_last_d1;

    reg signed [15:0] x_reg;
    reg signed [15:0] h_reg;
    reg signed [47:0] acc;

    // Circular buffer read address
    wire [ADDR_W-1:0] rd_addr = wr_ptr + k_cnt;

    // Post-MAC scaling computed from REGISTERED acc (fixes -3.216 ns setup violation)
    wire signed [47:0] abs_acc     = (acc < 0) ? -acc : acc;
    wire signed [47:0] shifted_acc = abs_acc >>> SHIFT;
    wire signed [15:0] sat_score   = (shifted_acc > 48'sd32767) ? 16'sd32767 : shifted_acc[15:0];

    // 2. DEDICATED BRAM BLOCK (Strictly synchronous, NO reset)
    always @(posedge clk) begin
        if (sample_valid) begin
            sample_buf[wr_ptr] <= sample_data;
        end
        x_reg <= sample_buf[rd_addr];
        h_reg <= template_rom[k_cnt];
    end

    // 3. Control FSM & DSP48E1 MAC Pipeline (Synchronous reset for DSP48 packing)
    always @(posedge clk) begin
        if (reset) begin
            wr_ptr        <= 0;
            k_cnt         <= 0;
            mac_active    <= 1'b0;
            mac_active_d1 <= 1'b0;
            mac_last      <= 1'b0;
            mac_last_d1   <= 1'b0;
            acc           <= 48'sd0;
            score_valid   <= 1'b0;
            score_out     <= 16'sd0;
            detected      <= 1'b0;
        end else begin
            score_valid <= 1'b0;

            // Stage 0: Advance write pointer & trigger 256-cycle MAC sweep
            if (sample_valid) begin
                wr_ptr     <= wr_ptr + 1'b1;
                k_cnt      <= 0;
                mac_active <= 1'b1;
                acc        <= 48'sd0;
            end else if (mac_active) begin
                if (k_cnt == L - 1)
                    mac_active <= 1'b0;
                else
                    k_cnt <= k_cnt + 1'b1;
            end

            // Stage 1: Pipeline alignment for 1-cycle BRAM read & final MAC stage
            mac_active_d1 <= mac_active;
            mac_last      <= (mac_active && (k_cnt == L - 1));
            mac_last_d1   <= mac_last;

            // Stage 2: Multiply-Accumulate (includes final k = L-1 step)
            if (mac_active_d1) begin
                acc <= acc + (x_reg * h_reg);
            end

            // Stage 3: Latch final scaled |score| and threshold flag one cycle later
            if (mac_last_d1) begin
                score_out   <= sat_score;
                detected    <= (sat_score > THRESHOLD);
                score_valid <= 1'b1;
            end
        end
    end

endmodule