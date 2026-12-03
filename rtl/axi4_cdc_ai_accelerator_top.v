`timescale 1ns / 1ps

module axi4_cdc_ai_accelerator_top #(
    parameter DATA_WIDTH = 32,
    parameter FIFO_ADDR_WIDTH = 4
) (
    // Bus Clock Domain (50 MHz System Bus)
    input  wire        clk_bus,
    input  wire        rst_bus_n,

    // Core Clock Domain (125+ MHz Compute Engine)
    input  wire        clk_core,
    input  wire        rst_core_n,
    input  wire        test_en,

    // AXI4-Lite Control & Status Interface (clk_bus)
    input  wire [4:0]  s_axi_awaddr,
    input  wire        s_axi_awvalid,
    output wire        s_axi_awready,
    input  wire [31:0] s_axi_wdata,
    input  wire [3:0]  s_axi_wstrb,
    input  wire        s_axi_wvalid,
    output wire        s_axi_wready,
    output wire [1:0]  s_axi_bresp,
    output wire        s_axi_bvalid,
    input  wire        s_axi_bready,
    input  wire [4:0]  s_axi_araddr,
    input  wire        s_axi_arvalid,
    output wire        s_axi_arready,
    output wire [31:0] s_axi_rdata,
    output wire [1:0]  s_axi_rresp,
    output wire        s_axi_rvalid,
    input  wire        s_axi_rready,

    // AXI4-Stream Input DMA Port (clk_bus)
    input  wire [31:0] s_axis_tdata,
    input  wire        s_axis_tvalid,
    input  wire        s_axis_tlast,
    output wire        s_axis_tready,

    // AXI4-Stream Output DMA Port (clk_bus)
    output wire [31:0] m_axis_tdata,
    output wire        m_axis_tvalid,
    output wire        m_axis_tlast,
    input  wire        m_axis_tready
);

    // CSR <-> Core interconnect wires
    wire        bus_start_pulse, bus_zero_skip_en, bus_soft_reset;
    wire [15:0] bus_num_tiles;
    wire        in_fifo_full, out_fifo_empty;
    wire        core_busy, core_done_pulse;
    wire [31:0] core_active_cycles, core_skipped_ops;

    wire [31:0] core_in_tdata, core_out_tdata;
    wire        core_in_tvalid, core_in_tlast, core_in_tready;
    wire        core_out_tvalid, core_out_tlast, core_out_tready;

    // Toggle-pulse CDC: start_pulse (clk_bus -> clk_core)
    reg        start_tog_bus;
    reg  [2:0] start_sync_core;
    wire       core_start_pulse = start_sync_core[2] ^ start_sync_core[1];

    always @(posedge clk_bus or negedge rst_bus_n) begin
        if (!rst_bus_n) start_tog_bus <= 1'b0;
        else if (bus_start_pulse) start_tog_bus <= ~start_tog_bus;
    end

    always @(posedge clk_core or negedge rst_core_n) begin
        if (!rst_core_n) start_sync_core <= 3'b000;
        else             start_sync_core <= {start_sync_core[1:0], start_tog_bus};
    end

    // Toggle-pulse CDC: done_pulse (clk_core -> clk_bus)
    reg        done_tog_core;
    reg  [2:0] done_sync_bus;
    wire       bus_done_pulse = done_sync_bus[2] ^ done_sync_bus[1];

    always @(posedge clk_core or negedge rst_core_n) begin
        if (!rst_core_n) done_tog_core <= 1'b0;
        else if (core_done_pulse) done_tog_core <= ~done_tog_core;
    end

    always @(posedge clk_bus or negedge rst_bus_n) begin
        if (!rst_bus_n) done_sync_bus <= 3'b000;
        else             done_sync_bus <= {done_sync_bus[1:0], done_tog_core};
    end

    // 2-FF Level Synchronizers (busy, zero_skip_en, soft_reset)
    reg [1:0] busy_sync_bus, zskip_sync_core, srst_sync_core;
    always @(posedge clk_bus or negedge rst_bus_n) begin
        if (!rst_bus_n) busy_sync_bus <= 2'b00;
        else             busy_sync_bus <= {busy_sync_bus[0], core_busy};
    end
    always @(posedge clk_core or negedge rst_core_n) begin
        if (!rst_core_n) begin
            zskip_sync_core <= 2'b11;
            srst_sync_core  <= 2'b00;
        end else begin
            zskip_sync_core <= {zskip_sync_core[0], bus_zero_skip_en};
            srst_sync_core  <= {srst_sync_core[0], bus_soft_reset};
        end
    end

    wire rst_core_eff_n = rst_core_n & ~srst_sync_core[1];

    axi4_lite_csr u_csr (
        .aclk(clk_bus), .aresetn(rst_bus_n),
        .s_axi_awaddr(s_axi_awaddr), .s_axi_awvalid(s_axi_awvalid), .s_axi_awready(s_axi_awready),
        .s_axi_wdata(s_axi_wdata), .s_axi_wstrb(s_axi_wstrb), .s_axi_wvalid(s_axi_wvalid), .s_axi_wready(s_axi_wready),
        .s_axi_bresp(s_axi_bresp), .s_axi_bvalid(s_axi_bvalid), .s_axi_bready(s_axi_bready),
        .s_axi_araddr(s_axi_araddr), .s_axi_arvalid(s_axi_arvalid), .s_axi_arready(s_axi_arready),
        .s_axi_rdata(s_axi_rdata), .s_axi_rresp(s_axi_rresp), .s_axi_rvalid(s_axi_rvalid), .s_axi_rready(s_axi_rready),
        .ctrl_start_pulse(bus_start_pulse), .ctrl_zero_skip_en(bus_zero_skip_en),
        .ctrl_soft_reset(bus_soft_reset), .cfg_num_tiles(bus_num_tiles),
        .stat_busy(busy_sync_bus[1]), .stat_done_pulse(bus_done_pulse),
        .stat_in_fifo_full(in_fifo_full), .stat_out_fifo_empty(out_fifo_empty),
        .perf_active_cycles(core_active_cycles), .perf_skipped_ops(core_skipped_ops)
    );

    axis_async_bridge #(.DATA_WIDTH(DATA_WIDTH), .ADDR_WIDTH(FIFO_ADDR_WIDTH)) u_bridge (
        .clk_bus(clk_bus), .rst_bus_n(rst_bus_n),
        .s_axis_tdata(s_axis_tdata), .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tlast(s_axis_tlast), .s_axis_tready(s_axis_tready),
        .m_axis_tdata(m_axis_tdata), .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tlast(m_axis_tlast), .m_axis_tready(m_axis_tready),
        .clk_core(clk_core), .rst_core_n(rst_core_eff_n),
        .core_in_tdata(core_in_tdata), .core_in_tvalid(core_in_tvalid),
        .core_in_tlast(core_in_tlast), .core_in_tready(core_in_tready),
        .core_out_tdata(core_out_tdata), .core_out_tvalid(core_out_tvalid),
        .core_out_tlast(core_out_tlast), .core_out_tready(core_out_tready),
        .in_fifo_full(in_fifo_full), .out_fifo_empty(out_fifo_empty)
    );

    zero_skip_mac_engine u_engine (
        .clk_core(clk_core), .rst_core_n(rst_core_eff_n), .test_en(test_en),
        .start_pulse(core_start_pulse), .zero_skip_en(zskip_sync_core[1]), .num_tiles(bus_num_tiles),
        .busy(core_busy), .done_pulse(core_done_pulse),
        .active_cycles(core_active_cycles), .skipped_ops(core_skipped_ops),
        .in_tdata(core_in_tdata), .in_tvalid(core_in_tvalid),
        .in_tlast(core_in_tlast), .in_tready(core_in_tready),
        .out_tdata(core_out_tdata), .out_tvalid(core_out_tvalid),
        .out_tlast(core_out_tlast), .out_tready(core_out_tready)
    );

endmodule
