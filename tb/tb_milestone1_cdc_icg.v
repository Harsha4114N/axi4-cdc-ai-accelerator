`timescale 1ns / 1ps

module tb_milestone1_cdc_icg;

    localparam DATA_WIDTH = 32;
    localparam ADDR_WIDTH = 4;
    localparam NUM_WORDS  = 256;

    reg wclk = 0;
    reg rclk = 0;
    always #10.0  wclk = ~wclk;
    always #3.75  rclk = ~rclk;

    reg                   wrst_n, rrst_n, winc, rinc;
    reg  [DATA_WIDTH-1:0] wdata;
    wire                  wfull, rempty;
    wire [DATA_WIDTH-1:0] rdata;
    reg                   icg_en, icg_test_en;
    wire                  gclk;

    async_fifo #(.DATA_WIDTH(DATA_WIDTH), .ADDR_WIDTH(ADDR_WIDTH)) dut_fifo (
        .wclk(wclk), .wrst_n(wrst_n), .winc(winc), .wdata(wdata), .wfull(wfull),
        .rclk(rclk), .rrst_n(rrst_n), .rinc(rinc), .rdata(rdata), .rempty(rempty)
    );

    icg_cell dut_icg (.clk(rclk), .en(icg_en), .test_en(icg_test_en), .gclk(gclk));

    reg [DATA_WIDTH-1:0] expected_mem [0:NUM_WORDS-1];
    integer wr_count = 0, rd_count = 0, errors = 0, i;

    initial begin
        $dumpfile("sim/milestone1_cdc_icg.vcd");
        $dumpvars(0, tb_milestone1_cdc_icg);

        for (i = 0; i < NUM_WORDS; i = i + 1)
            expected_mem[i] = 32'hA500_0000 + (i * 32'h0001_0003);

        wrst_n = 0; rrst_n = 0; winc = 0; wdata = 0;
        rinc = 0; icg_en = 0; icg_test_en = 0;
        #50; wrst_n = 1; rrst_n = 1; #30;

        // Verify ICG glitch-free enable toggle while rclk is high
        @(posedge rclk);
        #1.0 icg_en = 1'b1;
        if (gclk !== 1'b0) begin
            $display("[FAIL] ICG glitch detected!");
            errors = errors + 1;
        end
        #20 icg_en = 1'b0;

        fork
            begin
                while (wr_count < NUM_WORDS) begin
                    @(posedge wclk); #1;
                    if (!wfull && ((wr_count < 64) || ($random % 3 != 0))) begin
                        winc <= 1'b1;
                        wdata <= expected_mem[wr_count];
                        wr_count = wr_count + 1;
                    end else winc <= 1'b0;
                end
                @(posedge wclk); #1 winc <= 1'b0;
            end
            begin
                #400;
                while (rd_count < NUM_WORDS) begin
                    @(posedge rclk); #0.5;
                    if (!rempty && ($random % 2 == 0)) begin
                        if (rdata !== expected_mem[rd_count]) begin
                            $display("[FAIL] Word %0d mismatch! Exp %h, Got %h",
                                     rd_count, expected_mem[rd_count], rdata);
                            errors = errors + 1;
                        end
                        rinc <= 1'b1;
                        rd_count = rd_count + 1;
                    end else rinc <= 1'b0;
                end
                @(posedge rclk); #0.5 rinc <= 1'b0;
            end
        join

        #100;
        if (errors == 0 && rd_count == NUM_WORDS) begin
            $display("=========================================================");
            $display("[PASS] Milestone 1 CDC & ICG Verification Complete!");
            $display("       Transferred %0d words across 50MHz <-> 133.3MHz", rd_count);
            $display("=========================================================");
        end else $display("[FAIL] Milestone 1 failed with %0d errors.", errors);
        $finish;
    end
endmodule
