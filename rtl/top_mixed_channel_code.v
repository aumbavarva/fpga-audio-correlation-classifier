`timescale 1ns / 1ps

module uart_pc_test_top_2 (

    input  wire        CLK100MHZ,
    input  wire        BTNC,

    // Mode Switch:
    // SW[0] = 0 -> Single-Channel Baseline (115,200 baud, 2-byte TX)
    // SW[0] = 1 -> 4-Channel Classifier    (921,600 baud, 10-byte TX)
    input  wire [0:0]  SW,

    // ESP32 -> FPGA UART INPUT (Pmod JA1)
    input  wire        esp32_rx,

    // FPGA -> PC USB-UART OUTPUT (Onboard USB-UART bridge)
    output wire        UART_RXD_OUT,

    // 16-BIT LED DISPLAY
    output wire [15:0] LED

);

    // ==========================================
    // CLOCK & BAUD RATE CONFIGURATION
    // ==========================================
    localparam integer CLK_FREQ_HZ   = 100_000_000;
    localparam integer DATA_BITS     = 8;

    // Pipeline 0: 115,200 Baud
    localparam integer BAUD_P0       = 115200;
    localparam integer CLKS_BIT_P0   = (CLK_FREQ_HZ + BAUD_P0/2) / BAUD_P0; // 868

    // Pipeline 1: 921,600 Baud
    localparam integer BAUD_P1       = 921600;
    localparam integer CLKS_BIT_P1   = (CLK_FREQ_HZ + BAUD_P1/2) / BAUD_P1; // 109

    wire reset   = BTNC;
    wire sw_mode = SW[0];

    // Clamp inactive UART RX line to Idle High (1'b1)
    wire rx_p0 = (sw_mode == 1'b0) ? esp32_rx : 1'b1;
    wire rx_p1 = (sw_mode == 1'b1) ? esp32_rx : 1'b1;

    // =========================================================================
    // PIPELINE 0: SINGLE-CHANNEL BASELINE (115,200 BAUD, 2-BYTE TX)
    // =========================================================================
    wire [7:0]         p0_rx_data;
    wire               p0_rx_valid;
    wire               p0_framing_err;

    wire [7:0]         p0_rx_fifo_data;
    wire               p0_rx_fifo_full;
    wire               p0_rx_fifo_empty;
    wire [4:0]         p0_rx_fifo_count;
    wire               p0_rx_fifo_rd_en;

    wire signed [15:0] p0_sample_data;
    wire               p0_sample_valid;

    wire signed [15:0] p0_corr_score;
    wire               p0_corr_valid;
    wire               p0_corr_detected;

    wire [15:0]        p0_tx_fifo_data;
    wire               p0_tx_fifo_full;
    wire               p0_tx_fifo_empty;
    wire [4:0]         p0_tx_fifo_count;
    wire               p0_tx_fifo_wr_en;
    wire               p0_tx_fifo_rd_en;

    wire               p0_uart_busy;
    wire               p0_tx_sample_valid;
    wire               p0_tx_pin;
    wire [15:0]        p0_led;

    // 1. UART RX (115,200 baud)
    uart_rx #(
        .CLK_FREQ_HZ  (CLK_FREQ_HZ),
        .BAUD_RATE    (BAUD_P0),
        .DATA_BITS    (DATA_BITS),
        .CLKS_PER_BIT (CLKS_BIT_P0)
    ) uart_receiver_p0 (
        .clk           (CLK100MHZ),
        .reset         (reset),
        .rx            (rx_p0),
        .data_out      (p0_rx_data),
        .data_valid    (p0_rx_valid),
        .framing_error (p0_framing_err)
    );

    // 2. Input FIFO (8-bit, Depth 16)
    sync_fifo #(
        .DATA_WIDTH (8),
        .DEPTH      (16)
    ) uart_input_fifo_p0 (
        .clk   (CLK100MHZ),
        .reset (reset),
        .wr_en (p0_rx_valid && !p0_rx_fifo_full),
        .din   (p0_rx_data),
        .rd_en (p0_rx_fifo_rd_en),
        .dout  (p0_rx_fifo_data),
        .full  (p0_rx_fifo_full),
        .empty (p0_rx_fifo_empty),
        .count (p0_rx_fifo_count)
    );

    // 3. 16-Bit Sample Assembler
    sample_assembler #(
        .FIFO_DEPTH (16)
    ) assembler_p0 (
        .clk          (CLK100MHZ),
        .reset        (reset),
        .fifo_data    (p0_rx_fifo_data),
        .fifo_count   (p0_rx_fifo_count),
        .fifo_rd_en   (p0_rx_fifo_rd_en),
        .sample_data  (p0_sample_data),
        .sample_valid (p0_sample_valid)
    );

    // 4. Single-Channel 256-Tap BRAM Correlator
    correlator_single #(
        .L         (256),
        .ADDR_W    (8),
        .SHIFT     (20),
        .THRESHOLD (16'sd4293),
        .MEM_FILE  ("template_0.mem")
    ) dsp_correlator_p0 (
        .clk          (CLK100MHZ),
        .reset        (reset),
        .sample_valid (p0_sample_valid),
        .sample_data  (p0_sample_data),
        .score_valid  (p0_corr_valid),
        .score_out    (p0_corr_score),
        .detected     (p0_corr_detected)
    );

    // 5. LED Display Unit for Pipeline 0
    score_display #(
        .THRESHOLD   (16'sd4293),
        .HOLD_CYCLES (150_000_000)
    ) display_unit_p0 (
        .clk        (CLK100MHZ),
        .reset      (reset),
        .corr_valid (p0_corr_valid),
        .corr_score (p0_corr_score),
        .LED        (p0_led)
    );

    // 6. Output TX FIFO (16-bit, Depth 16)
    assign p0_tx_fifo_wr_en = p0_corr_valid && !p0_tx_fifo_full;

    sync_fifo #(
        .DATA_WIDTH (16),
        .DEPTH      (16)
    ) transmission_fifo_p0 (
        .clk   (CLK100MHZ),
        .reset (reset),
        .wr_en (p0_tx_fifo_wr_en),
        .din   (p0_corr_score),
        .rd_en (p0_tx_fifo_rd_en),
        .dout  (p0_tx_fifo_data),
        .full  (p0_tx_fifo_full),
        .empty (p0_tx_fifo_empty),
        .count (p0_tx_fifo_count)
    );

    // 7. 2-Byte UART TX (115,200 baud)
    assign p0_tx_sample_valid = !p0_tx_fifo_empty && !p0_uart_busy;
    assign p0_tx_fifo_rd_en   = p0_tx_sample_valid;

    sample_uart_tx pc_transmitter_p0 (
        .clk          (CLK100MHZ),
        .reset        (reset),
        .sample_data  (p0_tx_fifo_data),
        .sample_valid (p0_tx_sample_valid),
        .uart_tx_pin  (p0_tx_pin),
        .uart_busy    (p0_uart_busy)
    );

    // =========================================================================
    // PIPELINE 1: 4-CHANNEL PARALLEL CLASSIFIER (921,600 BAUD, 10-BYTE TX)
    // =========================================================================
    wire [7:0]         p1_rx_data;
    wire               p1_rx_valid;
    wire               p1_framing_err;

    wire [7:0]         p1_rx_fifo_data;
    wire               p1_rx_fifo_full;
    wire               p1_rx_fifo_empty;
    wire [4:0]         p1_rx_fifo_count;
    wire               p1_rx_fifo_rd_en;

    wire signed [15:0] p1_sample_data;
    wire               p1_sample_valid;

    wire               p1_score_valid;
    wire signed [15:0] p1_score_0, p1_score_1, p1_score_2, p1_score_3;
    wire [3:0]         p1_detected;
    wire [1:0]         p1_winner_id;
    wire signed [15:0] p1_winner_score;
    wire               p1_any_detected;

    wire               p1_tx_pin;
    wire               p1_tx_busy;

    // 1. UART RX (921,600 baud)
    uart_rx #(
        .CLK_FREQ_HZ  (CLK_FREQ_HZ),
        .BAUD_RATE    (BAUD_P1),
        .DATA_BITS    (DATA_BITS),
        .CLKS_PER_BIT (CLKS_BIT_P1)
    ) uart_receiver_p1 (
        .clk           (CLK100MHZ),
        .reset         (reset),
        .rx            (rx_p1),
        .data_out      (p1_rx_data),
        .data_valid    (p1_rx_valid),
        .framing_error (p1_framing_err)
    );

    // 2. Input FIFO (8-bit, Depth 16)
    sync_fifo #(
        .DATA_WIDTH (8),
        .DEPTH      (16)
    ) uart_input_fifo_p1 (
        .clk   (CLK100MHZ),
        .reset (reset),
        .wr_en (p1_rx_valid && !p1_rx_fifo_full),
        .din   (p1_rx_data),
        .rd_en (p1_rx_fifo_rd_en),
        .dout  (p1_rx_fifo_data),
        .full  (p1_rx_fifo_full),
        .empty (p1_rx_fifo_empty),
        .count (p1_rx_fifo_count)
    );

    // 3. 16-Bit Sample Assembler
    sample_assembler #(
        .FIFO_DEPTH (16)
    ) assembler_p1 (
        .clk          (CLK100MHZ),
        .reset        (reset),
        .fifo_data    (p1_rx_fifo_data),
        .fifo_count   (p1_rx_fifo_count),
        .fifo_rd_en   (p1_rx_fifo_rd_en),
        .sample_data  (p1_sample_data),
        .sample_valid (p1_sample_valid)
    );

    // 4. 4-Channel Parallel Correlator (horn, chirp, siren, buzzer)
    correlator_4ch #(
        .L        (256),
        .ADDR_W   (8),
        .SHIFT    (22),
        .THRESH_0 (16'sd2533), .MEM_0 ("template_0_horn.mem"),
        .THRESH_1 (16'sd2117), .MEM_1 ("template_1_chirp.mem"),
        .THRESH_2 (16'sd2972), .MEM_2 ("template_2_siren.mem"),
        .THRESH_3 (16'sd3042), .MEM_3 ("template_3_buzzer.mem")
    ) dsp_correlator_p1 (
        .clk          (CLK100MHZ),
        .reset        (reset),
        .sample_valid (p1_sample_valid),
        .sample_data  (p1_sample_data),
        .score_valid  (p1_score_valid),
        .score_0      (p1_score_0),
        .score_1      (p1_score_1),
        .score_2      (p1_score_2),
        .score_3      (p1_score_3),
        .detected     (p1_detected),
        .winner_id    (p1_winner_id),
        .winner_score (p1_winner_score),
        .any_detected (p1_any_detected)
    );

    // 5. 10-Byte Full Telemetry UART TX (921,600 baud)
    telemetry_uart_tx_10b #(
        .CLKS_PER_BIT (CLKS_BIT_P1)
    ) pc_transmitter_p1 (
        .clk          (CLK100MHZ),
        .reset        (reset),
        .tx_start     (p1_score_valid),
        .score_0      (p1_score_0),
        .score_1      (p1_score_1),
        .score_2      (p1_score_2),
        .score_3      (p1_score_3),
        .detected     (p1_detected),
        .winner_id    (p1_winner_id),
        .any_detected (p1_any_detected),
        .tx_serial    (p1_tx_pin),
        .tx_busy      (p1_tx_busy)
    );

    // 6. LED Hold Latch for 4-Channel Mode (holds winning class LEDs for 1.5s)
    reg [27:0] p1_hold_cnt;
    reg [3:0]  p1_led_det;
    reg [1:0]  p1_led_win;

    always @(posedge CLK100MHZ) begin
        if (reset) begin
            p1_hold_cnt <= 28'd0;
            p1_led_det  <= 4'b0000;
            p1_led_win  <= 2'd0;
        end else begin
            if (p1_score_valid && p1_any_detected) begin
                p1_hold_cnt <= 28'd150_000_000; // 1.5 seconds at 100 MHz
                p1_led_det  <= p1_detected;
                p1_led_win  <= p1_winner_id;
            end else if (p1_hold_cnt > 0) begin
                p1_hold_cnt <= p1_hold_cnt - 1'b1;
            end else begin
                p1_led_det  <= 4'b0000;
            end
        end
    end

    wire [15:0] p1_led = {
        1'b1,                    // LED[15]    : Always ON in 4-Ch mode
        (p1_hold_cnt > 0),       // LED[14]    : Any detection active
        p1_led_win,              // LED[13:12] : Winner ID (00=horn, 01=chirp, 10=siren, 11=buzzer)
        8'h00,                   // LED[11:4]  : Unused
        p1_led_det               // LED[3:0]   : Per-channel detection LEDs
    };

    // =========================================================================
    // OUTPUT MULTIPLEXING (UART TX & LEDs)
    // =========================================================================
    assign UART_RXD_OUT = (sw_mode == 1'b0) ? p0_tx_pin : p1_tx_pin;
    assign LED          = (sw_mode == 1'b0) ? p0_led    : p1_led;

endmodule