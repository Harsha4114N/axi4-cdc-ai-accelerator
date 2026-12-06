`timescale 1ns / 1ps
module tb_verilator_sva_cov;
    reg clk_bus = 0, clk_core = 0;
    always #10 clk_bus = ~clk_bus;
    always #4 clk_core = ~clk_core;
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
            @(posedge clk_bus); #1; awaddr <= addr; awvalid <= 1; wdata <= data; wstrb <= 4'hF; wvalid <= 1; bready <= 1;
            wait (awready && wready); @(posedge clk_bus); #1; awvalid <= 0; wvalid <= 0;
            wait (bvalid); @(posedge clk_bus); #1; bready <= 0;
        end
    endtask
    task send_beat(input [31:0] data, input last);
        begin
            @(posedge clk_bus); #1; s_axis_tdata <= data; s_axis_tvalid <= 1; s_axis_tlast <= last;
            wait (s_axis_tready); @(posedge clk_bus); #1; s_axis_tvalid <= 0; s_axis_tlast <= 0;
        end
    endtask
    function signed [7:0] gen_sparse_byte(input integer seed, input integer zero_pct);
        integer r;
        begin
            r = ($urandom(seed) % 100); if (r < 0) r = -r;
            gen_sparse_byte = (r < zero_pct) ? 8'sd0 : (8'sd1 + (r[3:0] - 8'sd7));
        end
    endfunction

    int exp_q [$], in_data_q [$];
    bit last_q [$], in_last_q [$];
    integer errors = 0, total_beats = 0;

    task run_random_batch(input integer num_t, input bit zskip, input integer z_pct, input bit stall_out, input bit prefill);
        integer t, r, k, rx_done = 0;
        reg signed [7:0] x[0:3], w[0:3];
        reg signed [31:0] sum;
        begin
            for (t = 0; t < num_t; t++) begin
                for (k = 0; k < 4; k++) x[k] = (t == 0) ? 8'sd0 : ((t == 1) ? 8'sd3 : gen_sparse_byte(t*17+k, z_pct));
                in_data_q.push_back({x[3], x[2], x[1], x[0]}); in_last_q.push_back(1'b0);
                for (r = 0; r < 4; r++) begin
                    sum = 0;
                    for (k = 0; k < 4; k++) begin
                        w[k] = (t == 1 && r == 0) ? 8'sd2 : gen_sparse_byte(t*53+r*7+k, z_pct);
                        sum = sum + (w[k] * x[k]);
                    end
                    exp_q.push_back(sum); last_q.push_back((t == num_t - 1) && (r == 3));
                    in_data_q.push_back({w[3], w[2], w[1], w[0]}); in_last_q.push_back((t == num_t - 1) && (r == 3));
                end
            end
            if (prefill) repeat (16) send_beat(in_data_q.pop_front(), in_last_q.pop_front());
            axi_write(5'h08, num_t);
            axi_write(5'h00, zskip ? 32'h3 : 32'h1);
            fork
                while (in_data_q.size() > 0) send_beat(in_data_q.pop_front(), in_last_q.pop_front());
                begin
                    while (rx_done < num_t * 4) begin
                        @(posedge clk_bus); #1;
                        m_axis_tready <= stall_out ? (($urandom % 4) != 0) : 1'b1;
                        if (m_axis_tvalid && m_axis_tready) begin
                            if ($signed(m_axis_tdata) !== exp_q.pop_front()) errors++;
                            if (m_axis_tlast !== last_q.pop_front()) errors++;
                            rx_done++; total_beats++;
                        end
                    end
                    m_axis_tready <= 1'b1;
                end
            join
            #60;
        end
    endtask

    initial begin
        rst_bus_n = 0; rst_core_n = 0; test_en = 0;
        awvalid = 0; wvalid = 0; bready = 0; arvalid = 0; rready = 0;
        s_axis_tdata = 0; s_axis_tvalid = 0; s_axis_tlast = 0; m_axis_tready = 1;
        #50; rst_bus_n = 1; rst_core_n = 1; #40;
        run_random_batch(8, 1'b1, 55, 1'b1, 1'b1);
        run_random_batch(4, 1'b0, 60, 1'b0, 1'b0);
        axi_write(5'h00, 32'h4); #40;
        axi_write(5'h00, 32'h0); #40;
        run_random_batch(2, 1'b1, 50, 1'b0, 1'b0);
        $display("[SVA + COV PASS] Random Output Beats Verified=%0d | Scoreboard Errors=%0d", total_beats, errors);
        if (errors != 0) $fatal(1, "Scoreboard mismatch");
        $finish;
    end
endmodule
