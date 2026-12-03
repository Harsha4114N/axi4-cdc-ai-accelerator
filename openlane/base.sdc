create_clock -name clk_bus  -period 20.0 [get_ports clk_bus]
create_clock -name clk_core -period 14.0 [get_ports clk_core]

set_clock_groups -asynchronous \
    -group [get_clocks clk_bus] \
    -group [get_clocks clk_core]

set bus_in_ports [get_ports {
    rst_bus_n s_axi_awaddr* s_axi_awvalid s_axi_wdata* s_axi_wstrb*
    s_axi_wvalid s_axi_bready s_axi_araddr* s_axi_arvalid s_axi_rready
    s_axis_tdata* s_axis_tvalid s_axis_tlast m_axis_tready
}]
set bus_out_ports [get_ports {
    s_axi_awready s_axi_wready s_axi_bresp* s_axi_bvalid s_axi_arready
    s_axi_rdata* s_axi_rresp* s_axi_rvalid s_axis_tready
    m_axis_tdata* m_axis_tvalid m_axis_tlast
}]

set_input_delay  2.0 -clock clk_bus  $bus_in_ports
set_output_delay 2.0 -clock clk_bus  $bus_out_ports
set_input_delay  1.5 -clock clk_core [get_ports {rst_core_n test_en}]
