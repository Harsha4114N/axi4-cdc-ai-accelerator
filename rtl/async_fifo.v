`timescale 1ns / 1ps

module async_fifo #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 4
) (
    input  wire                  wclk,
    input  wire                  wrst_n,
    input  wire                  winc,
    input  wire [DATA_WIDTH-1:0] wdata,
    output reg                   wfull,

    input  wire                  rclk,
    input  wire                  rrst_n,
    input  wire                  rinc,
    output wire [DATA_WIDTH-1:0] rdata,
    output reg                   rempty
);

    localparam DEPTH = 1 << ADDR_WIDTH;
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    reg  [ADDR_WIDTH:0] wbin, wptr;
    wire [ADDR_WIDTH:0] wbin_next, wgray_next;

    reg  [ADDR_WIDTH:0] rbin, rptr;
    wire [ADDR_WIDTH:0] rbin_next, rgray_next;

    reg [ADDR_WIDTH:0] rq1_wptr, rq2_wptr;
    reg [ADDR_WIDTH:0] wq1_rptr, wq2_rptr;

    wire [ADDR_WIDTH-1:0] waddr = wbin[ADDR_WIDTH-1:0];
    wire [ADDR_WIDTH-1:0] raddr = rbin[ADDR_WIDTH-1:0];

    always @(posedge wclk) begin
        if (winc && !wfull) mem[waddr] <= wdata;
    end

    assign rdata = mem[raddr];

    // Write pointer & full flag (wclk domain)
    assign wbin_next  = wbin + (winc & ~wfull);
    assign wgray_next = (wbin_next >> 1) ^ wbin_next;

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin <= 0;
            wptr <= 0;
        end else begin
            wbin <= wbin_next;
            wptr <= wgray_next;
        end
    end

    wire wfull_val = (wgray_next == {~rq2_wptr[ADDR_WIDTH:ADDR_WIDTH-1], rq2_wptr[ADDR_WIDTH-2:0]});

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) wfull <= 1'b0;
        else         wfull <= wfull_val;
    end

    // Read pointer & empty flag (rclk domain)
    assign rbin_next  = rbin + (rinc & ~rempty);
    assign rgray_next = (rbin_next >> 1) ^ rbin_next;

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin <= 0;
            rptr <= 0;
        end else begin
            rbin <= rbin_next;
            rptr <= rgray_next;
        end
    end

    wire rempty_val = (rgray_next == wq2_rptr);

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) rempty <= 1'b1;
        else         rempty <= rempty_val;
    end

    // 2-FF CDC Pointer Synchronizers
    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) {rq2_wptr, rq1_wptr} <= 0;
        else         {rq2_wptr, rq1_wptr} <= {rq1_wptr, rptr};
    end

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) {wq2_rptr, wq1_rptr} <= 0;
        else         {wq2_rptr, wq1_rptr} <= {wq1_rptr, wptr};
    end

endmodule
