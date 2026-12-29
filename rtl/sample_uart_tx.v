
`timescale 1ns / 1ps

module sample_uart_tx (
    input  wire clk,
    input  wire reset,

    // 16-bit sample input
    input  wire [15:0] sample_data,
    input  wire        sample_valid,

    // UART output to PC
    output wire uart_tx_pin,

    // Transmission status
    output wire uart_busy
);

    // ==========================================
    // FSM STATES
    // ==========================================

    localparam IDLE            = 3'd0;
    localparam WAIT_LOW_START  = 3'd1;
    localparam WAIT_LOW_DONE   = 3'd2;
    localparam WAIT_HIGH_START = 3'd3;
    localparam WAIT_HIGH_DONE  = 3'd4;

    reg [2:0] state;

    // ==========================================
    // TRANSMITTER SIGNALS
    // ==========================================

    reg [7:0] tx_data;
    reg       tx_start;

    wire tx_busy;

    // Hold the complete sample during transmission
    reg [15:0] sample_latched;

    // ==========================================
    // UART TRANSMITTER INSTANCE
    // ==========================================

    uart_tx transmitter (
        .clk     (clk),
        .reset   (reset),
        .start   (tx_start),
        .data_in (tx_data),
        .tx      (uart_tx_pin),
        .busy    (tx_busy)
    );

    // ==========================================
    // STATUS OUTPUT
    // ==========================================

    assign uart_busy = (state != IDLE) || tx_busy;

    // ==========================================
    // TRANSMISSION FSM
    // ==========================================

    always @(posedge clk or posedge reset) begin

        if (reset) begin
            state          <= IDLE;
            tx_data        <= 8'd0;
            tx_start       <= 1'b0;
            sample_latched <= 16'd0;
        end

        else begin

            // Default: one-clock start pulse
            tx_start <= 1'b0;

            case (state)

                // ----------------------------------
                // Wait for a new 16-bit sample
                // ----------------------------------

                IDLE: begin

                    if (sample_valid) begin

                        // Capture complete sample
                        sample_latched <= sample_data;

                        // Send lower byte first
                        tx_data  <= sample_data[7:0];
                        tx_start <= 1'b1;

                        state <= WAIT_LOW_START;
                    end

                end

                // ----------------------------------
                // Wait for lower-byte transmission
                // to begin
                // ----------------------------------

                WAIT_LOW_START: begin

                    if (tx_busy)
                        state <= WAIT_LOW_DONE;

                end

                // ----------------------------------
                // Wait for lower byte to finish
                // ----------------------------------

                WAIT_LOW_DONE: begin

                    if (!tx_busy) begin

                        // Send upper byte
                        tx_data  <= sample_latched[15:8];
                        tx_start <= 1'b1;

                        state <= WAIT_HIGH_START;
                    end

                end

                // ----------------------------------
                // Wait for upper-byte transmission
                // to begin
                // ----------------------------------

                WAIT_HIGH_START: begin

                    if (tx_busy)
                        state <= WAIT_HIGH_DONE;

                end

                // ----------------------------------
                // Wait for upper byte to finish
                // ----------------------------------

                WAIT_HIGH_DONE: begin

                    if (!tx_busy)
                        state <= IDLE;

                end

                default: begin
                    state <= IDLE;
                end

            endcase

        end

    end

endmodule
