`timescale 1ns / 1ps

module tb_top_accelerator;

    reg clk_bus  = 0;
    reg clk_core = 0;
    always #10.0 clk_bus  = ~clk_bus;   // 50 MHz system bus
    always #4.0  clk_core = ~clk_core;  // 125 MHz compute core

    reg rst_bus_n, rst_core_n, test_en;
    reg  [4:0]  awaddr, araddr;
    reg         awvalid, wvalid, bready, arvalid, rready;
    reg  [31:0] wdata;
    reg  [3:0]  wstrb;
    wire        awready, wready, bvalid, arready, rvalid;
    wire [1:0]  bresp, rresp;
    wire [31:0] rdata;

    reg  [31:0] s_axis_tdata;
    reg         s_axis_tvalid, s_axis_tlast;
    wire        s_axis_tready;
    wire [31:0] m_axis_tdata;
    wire        m_axis_tvalid, m_axis_tlast;
    reg         m_axis_tready;

    axi4_cdc_ai_accelerator_top dut (
        .clk_bus(clk_bus), .rst_bus_n(rst_bus_n),
        .clk_core(clk_core), .rst_core_n(rst_core_n), .test_en(test_en),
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

    task axi_write(input [4:0] addr, input [31:0] data);
        begin
            @(posedge clk_bus); #1;
            awaddr <= addr; awvalid <= 1'b1;
            wdata <= data; wstrb <= 4'hF; wvalid <= 1'b1; bready <= 1'b1;
            wait (awready && wready);
            @(posedge clk_bus); #1;
            awvalid <= 1'b0; wvalid <= 1'b0;
            wait (bvalid);
            @(posedge clk_bus); #1;
            bready <= 1'b0;
        end
    endtask

    task axi_read(input [4:0] addr, output [31:0] data_out);
        begin
            @(posedge clk_bus); #1;
            araddr <= addr; arvalid <= 1'b1; rready <= 1'b1;
            wait (arready);
            @(posedge clk_bus); #1;
            arvalid <= 1'b0;
            wait (rvalid);
            data_out = rdata;
            @(posedge clk_bus); #1;
            rready <= 1'b0;
        end
    endtask

    task send_beat(input [31:0] data, input last);
        begin
            @(posedge clk_bus); #1;
            s_axis_tdata <= data; s_axis_tvalid <= 1'b1; s_axis_tlast <= last;
            wait (s_axis_tready);
            @(posedge clk_bus); #1;
            s_axis_tvalid <= 1'b0; s_axis_tlast <= 1'b0;
        end
    endtask

    reg signed [31:0] expected [0:7];
    reg [31:0] status_val, cycles_val, skipped_val;
    integer rx_idx = 0, errors = 0;

    initial begin
        $dumpfile("sim/top_accelerator.vcd");
        $dumpvars(0, tb_top_accelerator);

        expected[0] = 32'sd12; expected[1] = 32'sd5;
        expected[2] = -32'sd4; expected[3] = 32'sd46;
        expected[4] = 32'sd20; expected[5] = 32'sd6;
        expected[6] = -32'sd22; expected[7] = 32'sd0;

        rst_bus_n = 0; rst_core_n = 0; test_en = 0;
        awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
        s_axis_tdata = 0; s_axis_tvalid = 0; s_axis_tlast = 0; m_axis_tready = 1;
        #50; rst_bus_n = 1; rst_core_n = 1; #40;

        // Configure 2 tiles & trigger start (zero_skip_en=1, start=1 -> 32'h3)
        axi_write(5'h08, 32'd2);
        axi_write(5'h00, 32'h3);

        fork
            begin
                // Tile 0: X=[2,-3,4,-5], 6 zero weights
                send_beat(32'hFB04_FD02, 1'b0);
                send_beat(32'h0204_0003, 1'b0);
                send_beat(32'h0200_FB00, 1'b0);
                send_beat(32'h0000_00FE, 1'b0);
                send_beat(32'hFC03_FC01, 1'b0);
                // Tile 1: X=[5,0,-2,0], 12 zero-operand lanes
                send_beat(32'h00FE_0005, 1'b0);
                send_beat(32'h0900_0704, 1'b0);
                send_beat(32'h08FD_0300, 1'b0);
                send_beat(32'h0501_FFFC, 1'b0);
                send_beat(32'hF900_0600, 1'b1);
            end
            begin
                while (rx_idx < 8) begin
                    @(posedge clk_bus); #1;
                    if (m_axis_tvalid && m_axis_tready) begin
                        if ($signed(m_axis_tdata) !== expected[rx_idx]) begin
                            $display("[FAIL] Out[%0d] Exp=%0d Got=%0d", rx_idx, expected[rx_idx], $signed(m_axis_tdata));
                            errors = errors + 1;
                        end
                        if (m_axis_tlast !== (rx_idx == 7)) errors = errors + 1;
                        rx_idx = rx_idx + 1;
                    end
                end
            end
        join

        #60;
        axi_read(5'h04, status_val);
        axi_read(5'h0C, cycles_val);
        axi_read(5'h10, skipped_val);
        if (status_val[1] !== 1'b1 || skipped_val !== 32'd18) errors = errors + 1;

        if (errors == 0) begin
            $display("=========================================================");
            $display("[PASS] Milestone 3 Full Top-Level Accelerator Verified!");
            $display("       Active Core Cycles : %0d", cycles_val);
            $display("       Zero-Skipped MACs  : %0d / 32 (56.25%% Gated)", skipped_val);
            $display("=========================================================");
        end else $display("[FAIL] Top-level failed with %0d errors.", errors);
        $finish;
    end
endmodule
