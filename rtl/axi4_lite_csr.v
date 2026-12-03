`timescale 1ns / 1ps

module axi4_lite_csr #(
    parameter ADDR_WIDTH = 5,
    parameter DATA_WIDTH = 32
) (
    input  wire                    aclk,
    input  wire                    aresetn,
    input  wire [ADDR_WIDTH-1:0]   s_axi_awaddr,
    input  wire                    s_axi_awvalid,
    output reg                     s_axi_awready,
    input  wire [DATA_WIDTH-1:0]   s_axi_wdata,
    input  wire [DATA_WIDTH/8-1:0] s_axi_wstrb,
    input  wire                    s_axi_wvalid,
    output reg                     s_axi_wready,
    output reg  [1:0]              s_axi_bresp,
    output reg                     s_axi_bvalid,
    input  wire                    s_axi_bready,
    input  wire [ADDR_WIDTH-1:0]   s_axi_araddr,
    input  wire                    s_axi_arvalid,
    output reg                     s_axi_arready,
    output reg  [DATA_WIDTH-1:0]   s_axi_rdata,
    output reg  [1:0]              s_axi_rresp,
    output reg                     s_axi_rvalid,
    input  wire                    s_axi_rready,
    output reg                     ctrl_start_pulse,
    output reg                     ctrl_zero_skip_en,
    output reg                     ctrl_soft_reset,
    output reg  [15:0]             cfg_num_tiles,
    input  wire                    stat_busy,
    input  wire                    stat_done_pulse,
    input  wire                    stat_in_fifo_full,
    input  wire                    stat_out_fifo_empty,
    input  wire [31:0]             perf_active_cycles,
    input  wire [31:0]             perf_skipped_ops
);
    reg [ADDR_WIDTH-1:0] awaddr_latched;
    reg                  aw_en;
    reg                  stat_done_sticky;

    wire slv_reg_wren = s_axi_wready && s_axi_wvalid && s_axi_awready && s_axi_awvalid;
    wire slv_reg_rden = s_axi_arready && s_axi_arvalid && ~s_axi_rvalid;

    // Write Address & Data Handshake
    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_awready  <= 1'b0;
            s_axi_wready   <= 1'b0;
            aw_en          <= 1'b1;
            awaddr_latched <= 0;
        end else begin
            if (~s_axi_awready && s_axi_awvalid && s_axi_wvalid && aw_en) begin
                s_axi_awready  <= 1'b1;
                s_axi_wready   <= 1'b1;
                awaddr_latched <= s_axi_awaddr;
                aw_en          <= 1'b0;
            end else begin
                s_axi_awready <= 1'b0;
                s_axi_wready  <= 1'b0;
                if (s_axi_bready && s_axi_bvalid) aw_en <= 1'b1;
            end
        end
    end

    // Register Write Logic & Sticky Done Tracking
    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            ctrl_start_pulse  <= 1'b0;
            ctrl_zero_skip_en <= 1'b1;
            ctrl_soft_reset   <= 1'b0;
            cfg_num_tiles     <= 16'd1;
            stat_done_sticky  <= 1'b0;
        end else begin
            ctrl_start_pulse <= 1'b0;
            if (stat_done_pulse) stat_done_sticky <= 1'b1;

            if (slv_reg_wren) begin
                case (awaddr_latched[4:2])
                    3'h0: begin // 0x00: CTRL_REG
                        if (s_axi_wstrb[0]) begin
                            if (s_axi_wdata[0]) begin
                                ctrl_start_pulse <= 1'b1;
                                stat_done_sticky <= 1'b0;
                            end
                            ctrl_zero_skip_en <= s_axi_wdata[1];
                            ctrl_soft_reset   <= s_axi_wdata[2];
                        end
                    end
                    3'h1: begin // 0x04: STATUS_REG (W1C on bit 1)
                        if (s_axi_wstrb[0] && s_axi_wdata[1])
                            stat_done_sticky <= 1'b0;
                    end
                    3'h2: begin // 0x08: TILE_COUNT_REG
                        if (s_axi_wstrb[0]) cfg_num_tiles[7:0]  <= s_axi_wdata[7:0];
                        if (s_axi_wstrb[1]) cfg_num_tiles[15:8] <= s_axi_wdata[15:8];
                    end
                    default: ;
                endcase
            end
        end
    end

    // Write Response & Read Channels
    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            s_axi_bvalid  <= 1'b0;
            s_axi_bresp   <= 2'b00;
            s_axi_arready <= 1'b0;
            s_axi_rvalid  <= 1'b0;
            s_axi_rresp   <= 2'b00;
            s_axi_rdata   <= 32'd0;
        end else begin
            if (slv_reg_wren && ~s_axi_bvalid) begin
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00;
            end else if (s_axi_bready && s_axi_bvalid) begin
                s_axi_bvalid <= 1'b0;
            end

            s_axi_arready <= (~s_axi_arready && s_axi_arvalid && ~s_axi_rvalid);
            if (slv_reg_rden) begin
                s_axi_rvalid <= 1'b1;
                s_axi_rresp  <= 2'b00;
                case (s_axi_araddr[4:2])
                    3'h0: s_axi_rdata <= {29'd0, ctrl_soft_reset, ctrl_zero_skip_en, 1'b0};
                    3'h1: s_axi_rdata <= {28'd0, stat_out_fifo_empty, stat_in_fifo_full, stat_done_sticky, stat_busy};
                    3'h2: s_axi_rdata <= {16'd0, cfg_num_tiles};
                    3'h3: s_axi_rdata <= perf_active_cycles;
                    3'h4: s_axi_rdata <= perf_skipped_ops;
                    3'h5: s_axi_rdata <= 32'hA104_2026;
                    default: s_axi_rdata <= 32'hDEAD_BEEF;
                endcase
            end else if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid <= 1'b0;
            end
        end
    end

endmodule
