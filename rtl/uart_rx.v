
`timescale 1ns / 1ps

module uart_rx #(
    parameter integer CLK_FREQ_HZ = 100_000_000,
    parameter integer BAUD_RATE   = 115200,
    parameter integer DATA_BITS   = 8,

    // Integer clock cycles per UART bit
    parameter integer CLKS_PER_BIT =
        (CLK_FREQ_HZ + BAUD_RATE/2) / BAUD_RATE
)(
    input  wire                  clk,
    input  wire                  reset,

    input  wire                  rx,

    output reg  [DATA_BITS-1:0]  data_out,
    output reg                   data_valid,
    output reg                   framing_error
);

    localparam integer HALF_BIT = CLKS_PER_BIT / 2;
    localparam integer COUNT_WIDTH =
        (CLKS_PER_BIT <= 2) ? 1 : $clog2(CLKS_PER_BIT);

    localparam [1:0] IDLE  = 2'b00;
    localparam [1:0] START = 2'b01;
    localparam [1:0] DATA  = 2'b10;
    localparam [1:0] STOP  = 2'b11;

    reg [1:0] state;

    reg [COUNT_WIDTH-1:0] clk_count;
    reg [$clog2(DATA_BITS+1)-1:0] bit_index;

    reg [DATA_BITS-1:0] rx_shift_reg;

    // Two-flip-flop synchronizer
    reg rx_sync_1;
    reg rx_sync_2;

    always @(posedge clk) begin
        if (reset) begin
            rx_sync_1 <= 1'b1;
            rx_sync_2 <= 1'b1;
        end
        else begin
            rx_sync_1 <= rx;
            rx_sync_2 <= rx_sync_1;
        end
    end

    // UART receiver state machine
    always @(posedge clk) begin

        if (reset) begin
            state         <= IDLE;
            clk_count     <= 0;
            bit_index     <= 0;
            rx_shift_reg  <= 0;
            data_out      <= 0;
            data_valid    <= 1'b0;
            framing_error <= 1'b0;
        end
        else begin

            // Default pulse outputs
            data_valid    <= 1'b0;
            framing_error <= 1'b0;

            case (state)

                // Wait for start bit
                IDLE: begin
                    clk_count <= 0;
                    bit_index <= 0;

                    if (rx_sync_2 == 1'b0) begin
                        state <= START;
                    end
                end

                // Verify start bit at its midpoint
                START: begin
                    if (clk_count == HALF_BIT-1) begin
                        clk_count <= 0;

                        if (rx_sync_2 == 1'b0) begin
                            state <= DATA;
                        end
                        else begin
                            state <= IDLE;
                        end
                    end
                    else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                // Sample data bits at their centers
                DATA: begin
                    if (clk_count == CLKS_PER_BIT-1) begin

                        clk_count <= 0;

                        rx_shift_reg[bit_index] <= rx_sync_2;

                        if (bit_index == DATA_BITS-1) begin
                            bit_index <= 0;
                            state <= STOP;
                        end
                        else begin
                            bit_index <= bit_index + 1'b1;
                        end

                    end
                    else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                // Check stop bit
                STOP: begin
                    if (clk_count == CLKS_PER_BIT-1) begin

                        clk_count <= 0;
                        state <= IDLE;

                        if (rx_sync_2 == 1'b1) begin
                            data_out   <= rx_shift_reg;
                            data_valid <= 1'b1;
                        end
                        else begin
                            framing_error <= 1'b1;
                        end

                    end
                    else begin
                        clk_count <= clk_count + 1'b1;
                    end
                end

                default: begin
                    state <= IDLE;
                    clk_count <= 0;
                end

            endcase
        end
    end

endmodule
