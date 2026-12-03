`timescale 1ns / 1ps

module tb_milestone2_axi;

    reg clk_bus  = 0;
    reg clk_core = 0;
    always #10.0 clk_bus  = ~clk_bus;   // 50 MHz system bus
    always #4.0  clk_core = ~clk_core;  // 125 MHz compute core

    reg rst_bus_n, rst_core_n;
    reg  [4:0]  awaddr, araddr;
    reg         awvalid, wvalid, bready, arvalid, rready;
    reg  [31:0] wdata;
    reg  [3:0]  wstrb;
    wire        awready, wready, bvalid, arready, rvalid;
    wire [1:0]  bresp, rresp;
    wire [31:0] rdata;

    wire        ctrl_start_pulse, ctrl_zero_skip_en, ctrl_soft_reset;
    wire [15:0] cfg_num_tiles;
    reg         stat_busy, stat_done_pulse;
    wire        in_fifo_full, out_fifo_empty;

    reg  [31:0] s_axis_tdata;
    reg         s_axis_tvalid, s_axis_tlast;
    wire        s_axis_tready;
    wire [31:0] m_axis_tdata;
    wire        m_axis_tvalid, m_axis_tlast;
    reg         m_axis_tready;

    wire [31:0] core_in_tdata, core_out_tdata;
    wire        core_in_tvalid, core_in_tlast, core_in_tready;
    wire        core_out_tvalid, core_out_tlast, core_out_tready;

    axi4_lite_csr u_csr (
        .aclk(clk_bus), .aresetn(rst_bus_n),
        .s_axi_awaddr(awaddr), .s_axi_awvalid(awvalid), .s_axi_awready(awready),
        .s_axi_wdata(wdata), .s_axi_wstrb(wstrb), .s_axi_wvalid(wvalid), .s_axi_wready(wready),
        .s_axi_bresp(bresp), .s_axi_bvalid(bvalid), .s_axi_bready(bready),
        .s_axi_araddr(araddr), .s_axi_arvalid(arvalid), .s_axi_arready(arready),
        .s_axi_rdata(rdata), .s_axi_rresp(rresp), .s_axi_rvalid(rvalid), .s_axi_rready(rready),
        .ctrl_start_pulse(ctrl_start_pulse), .ctrl_zero_skip_en(ctrl_zero_skip_en),
        .ctrl_soft_reset(ctrl_soft_reset), .cfg_num_tiles(cfg_num_tiles),
        .stat_busy(stat_busy), .stat_done_pulse(stat_done_pulse),
        .stat_in_fifo_full(in_fifo_full), .stat_out_fifo_empty(out_fifo_empty),
        .perf_active_cycles(32'd120), .perf_skipped_ops(32'd48)
    );

    axis_async_bridge u_bridge (
        .clk_bus(clk_bus), .rst_bus_n(rst_bus_n),
        .s_axis_tdata(s_axis_tdata), .s_axis_tvalid(s_axis_tvalid),
        .s_axis_tlast(s_axis_tlast), .s_axis_tready(s_axis_tready),
        .m_axis_tdata(m_axis_tdata), .m_axis_tvalid(m_axis_tvalid),
        .m_axis_tlast(m_axis_tlast), .m_axis_tready(m_axis_tready),
        .clk_core(clk_core), .rst_core_n(rst_core_n),
        .core_in_tdata(core_in_tdata), .core_in_tvalid(core_in_tvalid),
        .core_in_tlast(core_in_tlast), .core_in_tready(core_in_tready),
        .core_out_tdata(core_out_tdata), .core_out_tvalid(core_out_tvalid),
        .core_out_tlast(core_out_tlast), .core_out_tready(core_out_tready),
        .in_fifo_full(in_fifo_full), .out_fifo_empty(out_fifo_empty)
    );

    assign core_out_tdata  = core_in_tdata ^ 32'h55AA_00FF;
    assign core_out_tvalid = core_in_tvalid;
    assign core_out_tlast  = core_in_tlast;
    assign core_in_tready  = core_out_tready;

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

    reg [31:0] rd_val;
    integer tx_cnt = 0, rx_cnt = 0, errors = 0;

    initial begin
        $dumpfile("sim/milestone2_axi.vcd");
        $dumpvars(0, tb_milestone2_axi);
        rst_bus_n = 0; rst_core_n = 0;
        awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
        stat_busy = 0; stat_done_pulse = 0;
        s_axis_tvalid = 0; s_axis_tlast = 0; s_axis_tdata = 0; m_axis_tready = 0;
        #50; rst_bus_n = 1; rst_core_n = 1; #40;

        axi_read(5'h14, rd_val);
        if (rd_val !== 32'hA104_2026) begin $display("[FAIL] IP_ID: %h", rd_val); errors = errors + 1; end

        axi_write(5'h08, 32'd4);
        axi_read(5'h08, rd_val);
        if (rd_val[15:0] !== 16'd4) begin $display("[FAIL] TILE_COUNT: %h", rd_val); errors = errors + 1; end

        @(posedge clk_bus); #1 stat_done_pulse <= 1'b1;
        @(posedge clk_bus); #1 stat_done_pulse <= 1'b0;
        axi_read(5'h04, rd_val);
        if (rd_val[1] !== 1'b1) begin $display("[FAIL] Sticky done!"); errors = errors + 1; end
        axi_write(5'h04, 32'h2);
        axi_read(5'h04, rd_val);
        if (rd_val[1] !== 1'b0) begin $display("[FAIL] W1C clear!"); errors = errors + 1; end

        fork
            begin
                while (tx_cnt < 32) begin
                    @(posedge clk_bus); #1;
                    s_axis_tvalid <= 1'b1;
                    s_axis_tdata  <= 32'h1000_0000 + tx_cnt;
                    s_axis_tlast  <= (tx_cnt % 8 == 7);
                    if (s_axis_tvalid && s_axis_tready) tx_cnt = tx_cnt + 1;
                end
                @(posedge clk_bus); #1;
                s_axis_tvalid <= 1'b0; s_axis_tlast <= 1'b0;
            end
            begin
                while (rx_cnt < 32) begin
                    @(posedge clk_bus); #1;
                    m_axis_tready <= ($random % 2 == 0);
                    if (m_axis_tvalid && m_axis_tready) begin
                        if (m_axis_tdata !== ((32'h1000_0000 + rx_cnt) ^ 32'h55AA_00FF)) errors = errors + 1;
                        if (m_axis_tlast !== (rx_cnt % 8 == 7)) errors = errors + 1;
                        rx_cnt = rx_cnt + 1;
                    end
                end
            end
        join

        #60;
        if (errors == 0) begin
            $display("=========================================================");
            $display("[PASS] Milestone 2 AXI4-Lite CSR & AXI4-Stream CDC Passed!");
            $display("=========================================================");
        end else $display("[FAIL] Milestone 2 failed with %0d errors.", errors);
        $finish;
    end
endmodule
