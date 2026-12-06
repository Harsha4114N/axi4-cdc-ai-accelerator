`timescale 1ns / 1ps
module sva_top_checker (
    input wire clk_bus, rst_bus_n,
    input wire [4:0] s_axi_awaddr,
    input wire s_axi_awvalid, s_axi_awready,
    input wire [31:0] s_axi_wdata,
    input wire [3:0] s_axi_wstrb,
    input wire s_axi_wvalid, s_axi_wready,
    input wire [1:0] s_axi_bresp,
    input wire s_axi_bvalid, s_axi_bready,
    input wire [4:0] s_axi_araddr,
    input wire s_axi_arvalid, s_axi_arready,
    input wire [31:0] s_axi_rdata,
    input wire [1:0] s_axi_rresp,
    input wire s_axi_rvalid, s_axi_rready,
    input wire [31:0] s_axis_tdata,
    input wire s_axis_tvalid, s_axis_tlast, s_axis_tready,
    input wire [31:0] m_axis_tdata,
    input wire m_axis_tvalid, m_axis_tlast, m_axis_tready,
    input wire in_fifo_full, bus_soft_reset
);
    default clocking cb_bus @(posedge clk_bus); endclocking
    assert property (disable iff (!rst_bus_n) (s_axi_awvalid && !s_axi_awready) |=> (s_axi_awvalid && $stable(s_axi_awaddr)));
    assert property (disable iff (!rst_bus_n) (s_axi_wvalid && !s_axi_wready) |=> (s_axi_wvalid && $stable(s_axi_wdata) && $stable(s_axi_wstrb)));
    assert property (disable iff (!rst_bus_n) (s_axi_bvalid && !s_axi_bready) |=> (s_axi_bvalid && $stable(s_axi_bresp)));
    assert property (disable iff (!rst_bus_n) s_axi_bvalid |-> (s_axi_bresp == 2'b00));
    assert property (disable iff (!rst_bus_n) (s_axi_arvalid && !s_axi_arready) |=> (s_axi_arvalid && $stable(s_axi_araddr)));
    assert property (disable iff (!rst_bus_n) (s_axi_rvalid && !s_axi_rready) |=> (s_axi_rvalid && $stable(s_axi_rdata) && $stable(s_axi_rresp)));
    assert property (disable iff (!rst_bus_n) s_axi_rvalid |-> (s_axi_rresp == 2'b00));
    assert property (disable iff (!rst_bus_n) (s_axis_tvalid && !s_axis_tready) |=> (s_axis_tvalid && $stable(s_axis_tdata) && $stable(s_axis_tlast)));
    assert property (disable iff (!rst_bus_n) (m_axis_tvalid && !m_axis_tready) |=> (m_axis_tvalid && $stable(m_axis_tdata) && $stable(m_axis_tlast)));
    assert property (disable iff (!rst_bus_n) in_fifo_full |-> !s_axis_tready);
    cover property (disable iff (!rst_bus_n) in_fifo_full);
    cover property (disable iff (!rst_bus_n) m_axis_tvalid && !m_axis_tready);
    cover property (disable iff (!rst_bus_n) bus_soft_reset);
endmodule
module sva_engine_checker (
    input wire clk_core, rst_core_n, zero_skip_en, done_pulse,
    input wire [15:0] num_tiles, tiles_done,
    input wire in_tvalid, out_tready,
    input wire [2:0] state,
    input wire [1:0] row_idx,
    input wire [3:0] lane_en_s1, lane_is_zero
);
    default clocking cb_core @(posedge clk_core); endclocking
    assert property (disable iff (!rst_core_n) state <= 3'd4);
    assert property (disable iff (!rst_core_n) done_pulse |=> !done_pulse);
    genvar g;
    for (g = 0; g < 4; g = g + 1) begin : gen_icg_sva
        assert property (disable iff (!rst_core_n) (zero_skip_en && (state == 3'd2) && in_tvalid && lane_is_zero[g]) |=> !lane_en_s1[g]);
        assert property (disable iff (!rst_core_n) ((state == 3'd2) && in_tvalid && (!zero_skip_en || !lane_is_zero[g])) |=> lane_en_s1[g]);
    end
    cover property (disable iff (!rst_core_n) zero_skip_en && (state == 3'd2) && in_tvalid && (lane_is_zero == 4'hF));
    cover property (disable iff (!rst_core_n) zero_skip_en && (state == 3'd2) && in_tvalid && (lane_is_zero == 4'h0));
    cover property (disable iff (!rst_core_n) zero_skip_en && (state == 3'd2) && in_tvalid && (lane_is_zero != 4'h0) && (lane_is_zero != 4'hF));
    cover property (disable iff (!rst_core_n) !zero_skip_en && (state == 3'd2) && in_tvalid && (lane_is_zero == 4'hF));
    cover property (disable iff (!rst_core_n) (state == 3'd4) && out_tready && (row_idx == 2'd3) && ((tiles_done + 16'd1) < num_tiles));
endmodule
bind axi4_cdc_ai_accelerator_top sva_top_checker u_sva_top (.*);
bind zero_skip_mac_engine sva_engine_checker u_sva_eng (.*);
