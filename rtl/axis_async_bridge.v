`timescale 1ns / 1ps

module axis_async_bridge #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 4
) (
    // Bus Clock Domain (AXI4-Stream Slave IN & Master OUT)
    input  wire                  clk_bus,
    input  wire                  rst_bus_n,

    input  wire [DATA_WIDTH-1:0] s_axis_tdata,
    input  wire                  s_axis_tvalid,
    input  wire                  s_axis_tlast,
    output wire                  s_axis_tready,

    output wire [DATA_WIDTH-1:0] m_axis_tdata,
    output wire                  m_axis_tvalid,
    output wire                  m_axis_tlast,
    input  wire                  m_axis_tready,

    // Core Clock Domain (Internal Accelerator Streaming Ports)
    input  wire                  clk_core,
    input  wire                  rst_core_n,

    output wire [DATA_WIDTH-1:0] core_in_tdata,
    output wire                  core_in_tvalid,
    output wire                  core_in_tlast,
    input  wire                  core_in_tready,

    input  wire [DATA_WIDTH-1:0] core_out_tdata,
    input  wire                  core_out_tvalid,
    input  wire                  core_out_tlast,
    output wire                  core_out_tready,

    // Status Flags for CSR Telemetry
    output wire                  in_fifo_full,
    output wire                  out_fifo_empty
);

    wire in_wfull, in_rempty;
    wire out_wfull, out_rempty;

    // Slave AXI4-Stream (clk_bus) -> Core Input Stream (clk_core)
    assign s_axis_tready  = ~in_wfull;
    assign core_in_tvalid = ~in_rempty;
    assign in_fifo_full   = in_wfull;

    async_fifo #(
        .DATA_WIDTH(DATA_WIDTH + 1),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) u_in_axis_fifo (
        .wclk   (clk_bus),
        .wrst_n (rst_bus_n),
        .winc   (s_axis_tvalid & s_axis_tready),
        .wdata  ({s_axis_tlast, s_axis_tdata}),
        .wfull  (in_wfull),
        .rclk   (clk_core),
        .rrst_n (rst_core_n),
        .rinc   (core_in_tvalid & core_in_tready),
        .rdata  ({core_in_tlast, core_in_tdata}),
        .rempty (in_rempty)
    );

    // Core Output Stream (clk_core) -> Master AXI4-Stream (clk_bus)
    assign core_out_tready = ~out_wfull;
    assign m_axis_tvalid   = ~out_rempty;
    assign out_fifo_empty  = out_rempty;

    async_fifo #(
        .DATA_WIDTH(DATA_WIDTH + 1),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) u_out_axis_fifo (
        .wclk   (clk_core),
        .wrst_n (rst_core_n),
        .winc   (core_out_tvalid & core_out_tready),
        .wdata  ({core_out_tlast, core_out_tdata}),
        .wfull  (out_wfull),
        .rclk   (clk_bus),
        .rrst_n (rst_bus_n),
        .rinc   (m_axis_tvalid & m_axis_tready),
        .rdata  ({m_axis_tlast, m_axis_tdata}),
        .rempty (out_rempty)
    );

endmodule
