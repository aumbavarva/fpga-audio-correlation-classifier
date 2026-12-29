//`timescale 1ns / 1ps

//module sample_assembler #(

//    parameter FIFO_DEPTH = 16,
//    parameter COUNT_WIDTH = $clog2(FIFO_DEPTH + 1)
//)(
//    input  wire clk,
//    input  wire reset,

//    // FIFO interface
//    input  wire [7:0] fifo_data,
//    input  wire [COUNT_WIDTH-1:0] fifo_count,
//    output wire fifo_rd_en,

//    // 16-bit sample output
//    output reg signed [15:0] sample_data,
//    output reg sample_valid
//);

//    localparam IDLE      = 2'b00;
//    localparam READ_LOW  = 2'b01;
//    localparam READ_HIGH = 2'b10;

//    reg [1:0] state;
//    reg [7:0] low_byte;

//    // Read enable is combinational.
//    // The FIFO and assembler therefore operate on the same clock edge.
//    assign fifo_rd_en =
//        (state == READ_LOW) || (state == READ_HIGH);

//    always @(posedge clk or posedge reset) begin
//        if (reset) begin
//            state        <= IDLE;
//            low_byte     <= 8'd0;
//            sample_data  <= 16'sd0;
//            sample_valid <= 1'b0;
//        end
//        else begin

//            sample_valid <= 1'b0;

//            case (state)

//                IDLE: begin
//                    if (fifo_count >= 2)
//                        state <= READ_LOW;
//                end

//                READ_LOW: begin
//                    // Capture first byte and pop it from FIFO
//                    low_byte <= fifo_data;
//                    state <= READ_HIGH;
//                end

//                READ_HIGH: begin
//                    // Capture second byte and pop it from FIFO
//                    sample_data <= {fifo_data, low_byte};
//                    sample_valid <= 1'b1;
//                    state <= IDLE;
//                end

//                default: begin
//                    state <= IDLE;
//                end

//            endcase
//        end
//    end

//endmodule


module sample_assembler #(
    parameter FIFO_DEPTH   = 16,
    parameter COUNT_WIDTH  = $clog2(FIFO_DEPTH + 1),
    parameter TIMEOUT_CLKS = 200_000   // 2 ms at 100 MHz
)(
    input  wire clk,
    input  wire reset,

    // FIFO interface
    input  wire [7:0] fifo_data,
    input  wire [COUNT_WIDTH-1:0] fifo_count,
    output wire fifo_rd_en,

    // 16-bit sample output
    output reg signed [15:0] sample_data,
    output reg sample_valid
);

    localparam IDLE       = 2'b00;
    localparam READ_LOW   = 2'b01;
    localparam READ_HIGH  = 2'b10;
    localparam FLUSH_BYTE = 2'b11;     // Pops 1 orphan byte after timeout

    reg [1:0]  state;
    reg [7:0]  low_byte;
    reg [17:0] timeout_cnt;

    assign fifo_rd_en =
        (state == READ_LOW) || (state == READ_HIGH) || (state == FLUSH_BYTE);

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            state        <= IDLE;
            low_byte     <= 8'd0;
            sample_data  <= 16'sd0;
            sample_valid <= 1'b0;
            timeout_cnt  <= 18'd0;
        end
        else begin
            sample_valid <= 1'b0;

            case (state)
                IDLE: begin
                    if (fifo_count >= 2) begin
                        timeout_cnt <= 18'd0;
                        state       <= READ_LOW;
                    end
                    else if (fifo_count == 1) begin
                        if (timeout_cnt == TIMEOUT_CLKS - 1) begin
                            timeout_cnt <= 18'd0;
                            state       <= FLUSH_BYTE; // Discard stuck byte
                        end
                        else begin
                            timeout_cnt <= timeout_cnt + 1'b1;
                        end
                    end
                    else begin
                        timeout_cnt <= 18'd0;
                    end
                end

                READ_LOW: begin
                    low_byte <= fifo_data;
                    state    <= READ_HIGH;
                end

                READ_HIGH: begin
                    sample_data  <= {fifo_data, low_byte};
                    sample_valid <= 1'b1;
                    state        <= IDLE;
                end

                FLUSH_BYTE: begin
                    // fifo_rd_en is high for 1 clock, popping the orphan byte
                    state <= IDLE;
                end

                default: state <= IDLE;
            endcase
        end
    end
endmodule