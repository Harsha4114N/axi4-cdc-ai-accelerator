`timescale 1ns / 1ps

module zero_skip_mac_engine (
    input  wire        clk_core,
    input  wire        rst_core_n,
    input  wire        test_en,
    input  wire        start_pulse,
    input  wire        zero_skip_en,
    input  wire [15:0] num_tiles,
    output reg         busy,
    output reg         done_pulse,
    output reg  [31:0] active_cycles,
    output reg  [31:0] skipped_ops,
    input  wire [31:0] in_tdata,
    input  wire        in_tvalid,
    input  wire        in_tlast,
    output wire        in_tready,
    output wire [31:0] out_tdata,
    output wire        out_tvalid,
    output wire        out_tlast,
    input  wire        out_tready
);

    localparam S_IDLE = 3'd0, S_LOAD_ACT = 3'd1, S_MAC_ROW = 3'd2,
               S_DRAIN = 3'd3, S_STREAM = 3'd4;

    reg [2:0]  state;
    reg [15:0] tiles_done;
    reg [1:0]  row_idx, drain_cnt;

    reg signed [7:0]  x_vec [0:3];
    reg signed [31:0] acc   [0:3];
    reg signed [7:0]  w_s1  [0:3];
    reg signed [7:0]  x_s1  [0:3];
    reg [3:0]         lane_en_s1;
    reg               valid_s1;
    reg [1:0]         row_s1;

    wire [3:0]        gclk_lane;
    reg signed [15:0] prod_s2 [0:3];
    reg [3:0]         lane_en_s2;
    reg               valid_s2;
    reg [1:0]         row_s2;

    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : gen_lane_icg
            icg_cell u_lane_icg (
                .clk(clk_core), .en(lane_en_s1[g]),
                .test_en(test_en), .gclk(gclk_lane[g])
            );
        end
    endgenerate

    wire [7:0] w_byte [0:3];
    assign w_byte[0] = in_tdata[7:0];
    assign w_byte[1] = in_tdata[15:8];
    assign w_byte[2] = in_tdata[23:16];
    assign w_byte[3] = in_tdata[31:24];

    wire [3:0] lane_is_zero;
    assign lane_is_zero[0] = (w_byte[0] == 8'd0) || (x_vec[0] == 8'sd0);
    assign lane_is_zero[1] = (w_byte[1] == 8'd0) || (x_vec[1] == 8'sd0);
    assign lane_is_zero[2] = (w_byte[2] == 8'd0) || (x_vec[2] == 8'sd0);
    assign lane_is_zero[3] = (w_byte[3] == 8'd0) || (x_vec[3] == 8'sd0);

    wire [2:0] zero_cnt_beat = lane_is_zero[0] + lane_is_zero[1] +
                               lane_is_zero[2] + lane_is_zero[3];

    assign in_tready  = (state == S_LOAD_ACT) || (state == S_MAC_ROW);
    assign out_tvalid = (state == S_STREAM);
    assign out_tdata  = acc[row_idx];
    assign out_tlast  = (state == S_STREAM) && (row_idx == 2'd3) &&
                        ((tiles_done + 16'd1) >= num_tiles);

    // Stage 2: Clock-gated INT8 multipliers (only clock active non-zero lanes)
    generate
        for (g = 0; g < 4; g = g + 1) begin : gen_lane_mult
            always @(posedge gclk_lane[g] or negedge rst_core_n) begin
                if (!rst_core_n) prod_s2[g] <= 16'sd0;
                else             prod_s2[g] <= w_s1[g] * x_s1[g];
            end
        end
    endgenerate

    wire signed [31:0] term [0:3];
    assign term[0] = lane_en_s2[0] ? {{16{prod_s2[0][15]}}, prod_s2[0]} : 32'sd0;
    assign term[1] = lane_en_s2[1] ? {{16{prod_s2[1][15]}}, prod_s2[1]} : 32'sd0;
    assign term[2] = lane_en_s2[2] ? {{16{prod_s2[2][15]}}, prod_s2[2]} : 32'sd0;
    assign term[3] = lane_en_s2[3] ? {{16{prod_s2[3][15]}}, prod_s2[3]} : 32'sd0;

    integer i;
    always @(posedge clk_core or negedge rst_core_n) begin
        if (!rst_core_n) begin
            state <= S_IDLE; busy <= 1'b0; done_pulse <= 1'b0;
            tiles_done <= 16'd0; row_idx <= 2'd0; drain_cnt <= 2'd0;
            active_cycles <= 32'd0; skipped_ops <= 32'd0;
            valid_s1 <= 1'b0; lane_en_s1 <= 4'b0; row_s1 <= 2'd0;
            valid_s2 <= 1'b0; lane_en_s2 <= 4'b0; row_s2 <= 2'd0;
            for (i = 0; i < 4; i = i + 1) begin
                x_vec[i] <= 8'sd0; acc[i] <= 32'sd0;
                w_s1[i]  <= 8'sd0; x_s1[i] <= 8'sd0;
            end
        end else begin
            done_pulse <= 1'b0;
            valid_s1   <= 1'b0;
            lane_en_s1 <= 4'b0000;
            valid_s2   <= valid_s1;
            lane_en_s2 <= lane_en_s1;
            row_s2     <= row_s1;

            if (busy) active_cycles <= active_cycles + 32'd1;
            if (valid_s2) acc[row_s2] <= term[0] + term[1] + term[2] + term[3];

            case (state)
                S_IDLE: begin
                    if (start_pulse) begin
                        busy          <= 1'b1;
                        tiles_done    <= 16'd0;
                        active_cycles <= 32'd0;
                        skipped_ops   <= 32'd0;
                        state         <= S_LOAD_ACT;
                    end
                end
                S_LOAD_ACT: begin
                    if (in_tvalid) begin
                        x_vec[0] <= in_tdata[7:0];
                        x_vec[1] <= in_tdata[15:8];
                        x_vec[2] <= in_tdata[23:16];
                        x_vec[3] <= in_tdata[31:24];
                        row_idx  <= 2'd0;
                        state    <= S_MAC_ROW;
                    end
                end
                S_MAC_ROW: begin
                    if (in_tvalid) begin
                        valid_s1 <= 1'b1;
                        row_s1   <= row_idx;
                        for (i = 0; i < 4; i = i + 1) begin
                            w_s1[i]       <= w_byte[i];
                            x_s1[i]       <= x_vec[i];
                            lane_en_s1[i] <= zero_skip_en ? ~lane_is_zero[i] : 1'b1;
                        end
                        if (zero_skip_en)
                            skipped_ops <= skipped_ops + {29'd0, zero_cnt_beat};
                        if (row_idx == 2'd3) begin
                            drain_cnt <= 2'd0;
                            state     <= S_DRAIN;
                        end else begin
                            row_idx <= row_idx + 2'd1;
                        end
                    end
                end
                S_DRAIN: begin
                    if (drain_cnt == 2'd1) begin
                        row_idx <= 2'd0;
                        state   <= S_STREAM;
                    end else begin
                        drain_cnt <= drain_cnt + 2'd1;
                    end
                end
                S_STREAM: begin
                    if (out_tready) begin
                        if (row_idx == 2'd3) begin
                            tiles_done <= tiles_done + 16'd1;
                            if ((tiles_done + 16'd1) >= num_tiles) begin
                                busy       <= 1'b0;
                                done_pulse <= 1'b1;
                                state      <= S_IDLE;
                            end else begin
                                state <= S_LOAD_ACT;
                            end
                        end else begin
                            row_idx <= row_idx + 2'd1;
                        end
                    end
                end
                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
