`timescale 1ns / 1ps

module correlator_varA_64tap #(
    parameter integer       L         = 64,
    parameter integer       SHIFT     = 20,          // 22 - log2(4) for 64-tap scaling
    parameter signed [15:0] THRESHOLD = 16'sd4293,
    parameter               MEM_FILE  = "template_0.mem"
)(
    input  wire               clk,
    input  wire               reset,
    input  wire               sample_valid,
    input  wire signed [15:0] sample_data,

    output reg                score_valid,
    output reg  signed [15:0] score_out,
    output reg                detected
);

    localparam integer ADDR_W = $clog2(L); // 6 bits for L = 64

    // 1. BRAM Template ROM & Circular Sample Buffer
    (* ram_style = "block" *) reg signed [15:0] sample_buf   [0:L-1];
    (* rom_style = "block" *) reg signed [15:0] template_rom [0:L-1];

    initial begin
        $readmemh(MEM_FILE, template_rom, 0, L-1);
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

    wire [ADDR_W-1:0]  rd_addr     = wr_ptr + k_cnt;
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

    // 3. Control FSM & DSP48E1 MAC Pipeline (Synchronous reset)
    always @(posedge clk) begin
        if (reset) begin
            wr_ptr        <= {ADDR_W{1'b0}};
            k_cnt         <= {ADDR_W{1'b0}};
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

            if (sample_valid) begin
                wr_ptr     <= wr_ptr + 1'b1;
                k_cnt      <= {ADDR_W{1'b0}};
                mac_active <= 1'b1;
                acc        <= 48'sd0;
            end else if (mac_active) begin
                if (k_cnt == L - 1)
                    mac_active <= 1'b0;
                else
                    k_cnt <= k_cnt + 1'b1;
            end

            mac_active_d1 <= mac_active;
            mac_last      <= (mac_active && (k_cnt == L - 1));
            mac_last_d1   <= mac_last;

            if (mac_active_d1) begin
                acc <= acc + (x_reg * h_reg);
            end

            if (mac_last_d1) begin
                score_out   <= sat_score;
                detected    <= (sat_score > THRESHOLD);
                score_valid <= 1'b1;
            end
        end
    end

endmodule