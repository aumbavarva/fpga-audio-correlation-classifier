
`timescale 1ns / 1ps

module uart_fifo_top (
    input  wire        CLK100MHZ,
    input  wire        BTNC,

    // ESP32 GPIO17 TX connected to Pmod JA1
    input  wire        esp32_rx,

    // Display complete 16-bit assembled sample
    output reg  [15:0] LED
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
    // UART FIFO SIGNALS
    // ==========================================

    wire [7:0] fifo_data;
    wire       fifo_full;
    wire       fifo_empty;
    wire [8:0] fifo_count;

    wire assembler_rd_en;

    // ==========================================
    // 16-BIT SAMPLE SIGNALS
    // ==========================================

    wire signed [15:0] sample_data;
    wire               sample_valid;

    // ==========================================
    // UART RECEIVER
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
    // 8-BIT UART INPUT FIFO
    // ==========================================

    sync_fifo #(
        .DATA_WIDTH (8),
        .DEPTH      (16)
    ) input_fifo (
        .clk     (CLK100MHZ),
        .reset   (reset),

        .wr_en   (rx_valid),
        .din     (rx_data),

        .rd_en   (assembler_rd_en),
        .dout    (fifo_data),

        .full    (fifo_full),
        .empty   (fifo_empty),
        .count   (fifo_count)
    );

    // ==========================================
    // 16-BIT SAMPLE ASSEMBLER
    // ==========================================

    sample_assembler #(
        .FIFO_DEPTH (16)
    ) assembler (
        .clk          (CLK100MHZ),
        .reset        (reset),

        .fifo_data    (fifo_data),
        .fifo_count   (fifo_count),
        .fifo_rd_en   (assembler_rd_en),

        .sample_data  (sample_data),
        .sample_valid (sample_valid)
    );
  

    // ==========================================
    // DISPLAY COMPLETE 16-BIT SAMPLE
    // ==========================================

    always @(posedge CLK100MHZ or posedge reset) begin
        if (reset) begin
            LED <= 16'd0;
        end
        else begin
            if (sample_valid)
                LED <= sample_data;
        end
    end

endmodule
