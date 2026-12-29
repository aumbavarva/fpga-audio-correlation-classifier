
`timescale 1ns / 1ps

module uart_rx_top (

    input  wire       CLK100MHZ,
    input  wire       BTNC,

    // UART input from ESP32 GPIO17
    input  wire       esp32_rx,

   output reg [15:0] LED

);

    // UART configuration
    localparam integer CLK_FREQ_HZ = 100_000_000;
    localparam integer BAUD_RATE   = 115200;
    localparam integer DATA_BITS   = 8;

    localparam integer CLKS_PER_BIT =
        (CLK_FREQ_HZ + BAUD_RATE/2) / BAUD_RATE;

    // UART receiver outputs
    wire [DATA_BITS-1:0] rx_data;
    wire                rx_valid;
    wire                framing_error;

    wire reset = BTNC;

    // UART RX instance
    uart_rx #(

        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE),
        .DATA_BITS   (DATA_BITS),
        .CLKS_PER_BIT(CLKS_PER_BIT)

    ) uart_receiver (

        .clk           (CLK100MHZ),
        .reset         (reset),

        .rx            (esp32_rx),

        .data_out      (rx_data),
        .data_valid    (rx_valid),
        .framing_error (framing_error)

    );

    // LED indicators
   // Display received byte on LED[7:0]
// LED[8] indicates framing error

always @(posedge CLK100MHZ or posedge BTNC) begin
    if (BTNC) begin
        LED <= 16'd0;
    end
    else begin
        if (sample_valid)
            LED <= sample_data;
    end
end
endmodule
