`timescale 1ns / 1ps
module tb_gls_power_bench;
    reg clk_bus = 0, clk_core = 0;
    always #10.0 clk_bus  = ~clk_bus;
    always #4.25 clk_core = ~clk_core;
    reg rst_bus_n, rst_core_n, test_en;
    reg [4:0] awaddr, araddr;
    reg awvalid, wvalid, bready, arvalid, rready;
    reg [31:0] wdata;
    reg [3:0] wstrb;
    wire awready, wready, bvalid, arready, rvalid;
    wire [1:0] bresp, rresp;
    wire [31:0] rdata;
    reg [31:0] s_axis_tdata;
    reg s_axis_tvalid, s_axis_tlast;
    wire s_axis_tready, m_axis_tvalid, m_axis_tlast;
    wire [31:0] m_axis_tdata;
    reg m_axis_tready;
    supply1 VPWR; supply0 VGND;
    axi4_cdc_ai_accelerator_top dut (
        .clk_bus(clk_bus), .rst_bus_n(rst_bus_n),
        .clk_core(clk_core), .rst_core_n(rst_core_n), .test_en(test_en),
        .VPWR(VPWR), .VGND(VGND),
        .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_araddr(araddr), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .s_axis_tdata(s_axis_tdata), .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tlast(s_axis_tlast), .s_axis_tready(s_axis_tready),
        .m_axis_tdata(m_axis_tdata), .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tlast(m_axis_tlast), .m_axis_tready(m_axis_tready)
    );
    initial $sdf_annotate("openlane/runs/RUN_2026-12-03_08-00-03/final/sdf/nom_tt_025C_1v80/axi4_cdc_ai_accelerator_top__nom_tt_025C_1v80.sdf", dut);
    task axi_write(input [4:0] addr, input [31:0] data);
        begin
            @(posedge clk_bus); #4; awaddr <= addr; awvalid <= 1; wdata <= data; wstrb <= 4'hF; wvalid <= 1; bready <= 1;
            wait (awready && wready); @(posedge clk_bus); #4; awvalid <= 0; wvalid <= 0;
            wait (bvalid); @(posedge clk_bus); #4; bready <= 0;
        end
    endtask
    task axi_read(input [4:0] addr, output [31:0] data_out);
        begin
            @(posedge clk_bus); #4; araddr <= addr; arvalid <= 1; rready <= 1;
            wait (arready); @(posedge clk_bus); #4; arvalid <= 0;
            wait (rvalid); data_out = rdata; @(posedge clk_bus); #4; rready <= 0;
        end
    endtask
    task send_beat(input [31:0] data, input last);
        begin
            @(posedge clk_bus); #4; s_axis_tdata <= data; s_axis_tvalid <= 1; s_axis_tlast <= last;
            wait (s_axis_tready); @(posedge clk_bus); #4; s_axis_tvalid <= 0; s_axis_tlast <= 0;
        end
    endtask
    reg [31:0] status_val, cycles_val, skipped_val;
    reg [1023:0] vcd_file;
    reg icg_off;
    integer t, r, rx_idx = 0, errors = 0;
    initial begin
        if (!$value$plusargs("VCD=%s", vcd_file)) vcd_file = "sim/pwr_icg_on.vcd";
        icg_off = $test$plusargs("ICG_OFF");
        $dumpfile(vcd_file); $dumpvars(0, dut); $dumpoff;
        rst_bus_n = 0; rst_core_n = 0; test_en = 0; awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
        s_axis_tdata = 0; s_axis_tvalid = 0; s_axis_tlast = 0; m_axis_tready = 1;
        #60; rst_bus_n = 1; rst_core_n = 1; #60;
        axi_write(5'h08, 32'd16);
        axi_write(5'h00, icg_off ? 32'h1 : 32'h3);
        $dumpon;
        fork
            begin
                for (t = 0; t < 16; t = t + 1) begin
                    send_beat(32'h0000_0002, 1'b0);
                    for (r = 0; r < 4; r = r + 1)
                        send_beat(32'h0102_0304 + (r * 32'h0404_0404), (t == 15) && (r == 3));
                end
            end
            begin
                while (rx_idx < 64) begin
                    @(posedge clk_bus); #4;
                    if (m_axis_tvalid && m_axis_tready) begin
                        if ($signed(m_axis_tdata) !== (((rx_idx % 4) + 1) * 8)) errors = errors + 1;
                        if (m_axis_tlast !== (rx_idx == 63)) errors = errors + 1;
                        rx_idx = rx_idx + 1;
                    end
                end
            end
        join
        $dumpoff; #80;
        axi_read(5'h04, status_val); axi_read(5'h0C, cycles_val); axi_read(5'h10, skipped_val);
        if (status_val[1] !== 1'b1 || (!icg_off && skipped_val !== 32'd192) || (icg_off && skipped_val !== 32'd0)) errors = errors + 1;
        $display("[PWR BENCH %s] Errors=%0d | Cycles=%0d | Skipped=%0d/256", icg_off ? "ICG_OFF" : "ICG_ON ", errors, cycles_val, skipped_val);
        $finish;
    end
endmodule
