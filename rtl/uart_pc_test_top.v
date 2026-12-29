
`timescale 1ns / 1ps

module uart_pc_test_top (

    input  wire        CLK100MHZ,
    input  wire        BTNC,

    // ==========================================
    // ESP32 -> FPGA UART INPUT
    // ESP32 GPIO17 TX connected to Pmod JA1
    // ==========================================

    input  wire        esp32_rx,

    // ==========================================
    // FPGA -> PC USB-UART OUTPUT
    // Onboard USB-UART bridge through J6
    // ==========================================

    output wire        UART_RXD_OUT,

    // ==========================================
    // 16-BIT SAMPLE DISPLAY
    // ==========================================

//    output reg  [15:0] LED
output wire [15:0] LED

);

    // ==========================================
    // UART CONFIGURATION
    // ==========================================

    localparam integer CLK_FREQ_HZ = 100_000_000;
    localparam integer BAUD_RATE   = 115200;
    localparam integer DATA_BITS   = 8;

    localparam integer CLKS_PER_BIT =
        (CLK_FREQ_HZ + BAUD_RATE/2) / BAUD_RATE;

    wire reset = BTNC;

    // ==========================================
    // UART RX SIGNALS
    // ==========================================

    wire [7:0] rx_data;
    wire       rx_valid;
    wire       framing_error;

    // ==========================================
    // UART INPUT FIFO SIGNALS
    // ==========================================

    wire [7:0] rx_fifo_data;
    wire       rx_fifo_full;
    wire       rx_fifo_empty;
    wire [4:0] rx_fifo_count;

    wire       rx_fifo_rd_en;

    // ==========================================
    // 16-BIT SAMPLE ASSEMBLER SIGNALS
    // ==========================================

    wire signed [15:0] sample_data;
    wire               sample_valid;

    // ==========================================
    // DSP / TRANSMISSION FIFO SIGNALS
    // ==========================================

    wire [15:0] tx_fifo_data;
    wire        tx_fifo_full;
    wire        tx_fifo_empty;
    wire [4:0]  tx_fifo_count;

    wire        tx_fifo_wr_en;
    wire        tx_fifo_rd_en;

    // ==========================================
    // UART TX CONTROLLER SIGNALS
    // ==========================================

    wire pc_uart_busy;
    wire tx_sample_valid;

    // ==========================================
    // 1. UART RECEIVER
    // Receives bytes from ESP32
    // ==========================================

    uart_rx #(

        .CLK_FREQ_HZ  (CLK_FREQ_HZ),
        .BAUD_RATE    (BAUD_RATE),
        .DATA_BITS    (DATA_BITS),
        .CLKS_PER_BIT (CLKS_PER_BIT)

    ) uart_receiver (

        .clk           (CLK100MHZ),
        .reset         (reset),

        .rx            (esp32_rx),

        .data_out      (rx_data),
        .data_valid    (rx_valid),
        .framing_error (framing_error)

    );

    // ==========================================
    // 2. UART INPUT FIFO
    // Stores incoming 8-bit bytes
    // Depth = 16
    // ==========================================

    sync_fifo #(

        .DATA_WIDTH (8),
        .DEPTH      (16)

    ) uart_input_fifo (

        .clk   (CLK100MHZ),
        .reset (reset),

        .wr_en (rx_valid && !rx_fifo_full),
        .din   (rx_data),

        .rd_en (rx_fifo_rd_en),
        .dout  (rx_fifo_data),

        .full  (rx_fifo_full),
        .empty (rx_fifo_empty),
        .count (rx_fifo_count)

    );

    // ==========================================
    // 3. 16-BIT SAMPLE ASSEMBLER
    // Combines two 8-bit bytes
    // ==========================================

    sample_assembler #(

        .FIFO_DEPTH (16)

    ) assembler (

        .clk          (CLK100MHZ),
        .reset        (reset),

        .fifo_data    (rx_fifo_data),
        .fifo_count   (rx_fifo_count),
        .fifo_rd_en   (rx_fifo_rd_en),

        .sample_data  (sample_data),
        .sample_valid (sample_valid)

    );
    
      ///// correlator single //////
    wire signed [15:0] corr_score;
    wire               corr_valid;
    wire               corr_detected;

//    correlator_single #(
//        .L         (256),
//        .SHIFT     (22),
//        .THRESHOLD (16'sd4293),
//        .MEM_FILE  ("template_0.mem")
//    ) dsp_correlator (
//        .clk          (CLK100MHZ),
//        .reset        (reset),
//        .sample_valid (sample_valid),
//        .sample_data  (sample_data),
//        .score_valid  (corr_valid),
//        .score_out    (corr_score),
//        .detected     (corr_detected)
//    );
    
    correlator_varB_64dsp #(
    .L(64), .SHIFT(20), .THRESHOLD(16'sd4293), .MEM_FILE("template_0.mem")
) dsp_correlator (   .clk  (CLK100MHZ),
          .reset        (reset),
          .sample_valid (sample_valid),
          .sample_data  (sample_data),
          .score_valid  (corr_valid),
          .score_out    (corr_score),
          .detected     (corr_detected));
    // ==========================================
    // 4. DISPLAY ASSEMBLED SAMPLE
    // ==========================================

//   always @(posedge CLK100MHZ or posedge reset) begin
//        if (reset) begin
//            LED <= 16'd0;
//        end else if (corr_valid) begin
//            LED[15]   <= corr_detected;     // Lights up when |score| > 4293
//            LED[14:0] <= corr_score[14:0];  // Live correlation score magnitude
//        end
//    end

// Hold LED[15] ON for 0.5 seconds (50,000,000 clocks) on any match
    reg [25:0] det_hold_cnt;

//    always @(posedge CLK100MHZ or posedge reset) begin
//        if (reset) begin
//            LED          <= 16'd0;
//            det_hold_cnt <= 26'd0;
//        end
//        else begin
//            if (corr_valid) begin
//                LED[14:0] <= corr_score[14:0];
//                if (corr_detected)
//                    det_hold_cnt <= 26'd50_000_000;
//            end

//            if (det_hold_cnt > 0) begin
//                LED[15]      <= 1'b1;
//                det_hold_cnt <= det_hold_cnt - 1'b1;
//            end
//            else begin
//                LED[15] <= 1'b0;
//            end
//        end
//    end

score_display #(
    .THRESHOLD   (16'sd4293),
    .HOLD_CYCLES (150_000_000)
) display_unit (
    .clk        (CLK100MHZ),
    .reset      (reset),
    .corr_valid (corr_valid),
    .corr_score (corr_score),
    .LED        (LED)
);

    // ==========================================
    // 5. 16-BIT OUTPUT FIFO
    // Stores assembled samples until UART TX
    // is ready to transmit them
    // Depth = 16 samples
    // ==========================================

    assign tx_fifo_wr_en = corr_valid && !tx_fifo_full;
    // Inside transmission_fifo instance: change .din(sample_data) -> .din(corr_score)

    sync_fifo #(

        .DATA_WIDTH (16),
        .DEPTH      (16)

    ) transmission_fifo (

        .clk   (CLK100MHZ),
        .reset (reset),

        .wr_en (tx_fifo_wr_en),
        .din   (corr_score),

        .rd_en (tx_fifo_rd_en),
        .dout  (tx_fifo_data),

        .full  (tx_fifo_full),
        .empty (tx_fifo_empty),
        .count (tx_fifo_count)

    );

    // ==========================================
    // 6. OUTPUT FIFO -> UART TX HANDSHAKE
    // Read one sample when transmitter is idle
    // ==========================================

    assign tx_sample_valid = !tx_fifo_empty && !pc_uart_busy;

    assign tx_fifo_rd_en = tx_sample_valid;

    // ==========================================
    // 7. FPGA UART TRANSMITTER
    // Sends each 16-bit sample as two bytes
    // Low byte first, then high byte
    // ==========================================

    sample_uart_tx pc_transmitter (

        .clk          (CLK100MHZ),
        .reset        (reset),

        .sample_data  (tx_fifo_data),
        .sample_valid (tx_sample_valid),

        .uart_tx_pin  (UART_RXD_OUT),
        .uart_busy    (pc_uart_busy)

    );

endmodule
