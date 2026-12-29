
`timescale 1ns / 1ps

module sync_fifo #(
    parameter integer DATA_WIDTH = 8,
    parameter integer DEPTH      = 16,

    parameter integer ADDR_WIDTH =
        (DEPTH <= 1) ? 1 : $clog2(DEPTH),

    parameter integer COUNT_WIDTH =
        $clog2(DEPTH + 1)
)(
    input  wire                     clk,
    input  wire                     reset,

    // Write interface
    input  wire                     wr_en,
    input  wire [DATA_WIDTH-1:0]    din,

    // Read interface
    input  wire                     rd_en,
    output wire [DATA_WIDTH-1:0]    dout,

    // FIFO status
    output wire                     full,
    output wire                     empty,
    output reg  [COUNT_WIDTH-1:0]   count
);

    // FIFO memory
    reg [DATA_WIDTH-1:0] memory [0:DEPTH-1];

    // Read and write pointers
    reg [ADDR_WIDTH-1:0] wr_ptr;
    reg [ADDR_WIDTH-1:0] rd_ptr;

    // Accepted operations
    wire do_read;
    wire do_write;

    assign full  = (count == DEPTH);
    assign empty = (count == 0);

    // First-word fall-through:
    // Oldest data is visible whenever FIFO is not empty.
    assign dout = memory[rd_ptr];

    // A read is accepted only when data is available.
    assign do_read = rd_en && !empty;

    // Permit a write when not full.
    // Also permit simultaneous read/write when full,
    // because the read frees one location.
    assign do_write =
        wr_en && (!full || do_read);

    always @(posedge clk) begin

        if (reset) begin

            wr_ptr <= 0;
            rd_ptr <= 0;
            count  <= 0;

        end

        else begin

            // WRITE OPERATION
            if (do_write) begin

                memory[wr_ptr] <= din;

                // Wrap write pointer at FIFO depth
                if (wr_ptr == DEPTH-1)
                    wr_ptr <= 0;
                else
                    wr_ptr <= wr_ptr + 1'b1;

            end

            // READ OPERATION
            if (do_read) begin

                // Wrap read pointer at FIFO depth
                if (rd_ptr == DEPTH-1)
                    rd_ptr <= 0;
                else
                    rd_ptr <= rd_ptr + 1'b1;

            end

            // OCCUPANCY COUNTER
            case ({do_write, do_read})

                2'b10: count <= count + 1'b1;

                2'b01: count <= count - 1'b1;

                // Simultaneous read and write:
                // Occupancy remains unchanged.
                2'b11: count <= count;

                2'b00: count <= count;

            endcase

        end
    end

endmodule
