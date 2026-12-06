module async_fifo_props #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 4
) (
    input wire                  wclk, wrst_n, winc, wfull,
    input wire [DATA_WIDTH-1:0] wdata,
    input wire [ADDR_WIDTH:0]   wbin, wptr,
    input wire                  rclk, rrst_n, rinc, rempty,
    input wire [DATA_WIDTH-1:0] rdata,
    input wire [ADDR_WIDTH:0]   rbin, rptr
);
    localparam DEPTH = 1 << ADDR_WIDTH;

    reg f_past_valid = 0, f_prev_wclk = 0, f_prev_rclk = 0;
    reg [ADDR_WIDTH:0] f_prev_wptr = 0, f_prev_rptr = 0;
    wire wclk_pos = f_past_valid && !f_prev_wclk && wclk;
    wire rclk_pos = f_past_valid && !f_prev_rclk && rclk;

    (* anyconst *) wire [ADDR_WIDTH:0] f_watch_addr;
    reg f_watch_valid = 0;
    reg [DATA_WIDTH-1:0] f_watch_data = 0;
    wire [ADDR_WIDTH:0] f_fill = wbin - rbin;

    always @($global_clock) begin
        f_past_valid <= 1'b1;
        f_prev_wclk <= wclk; f_prev_rclk <= rclk;
        f_prev_wptr <= wptr; f_prev_rptr <= rptr;
        if (!f_past_valid) begin
            assume (!wrst_n && !rrst_n && !wclk && !rclk);
        end else begin
            assume (wrst_n && rrst_n);
            if (!wclk_pos) begin assume ($stable(winc)); assume ($stable(wdata)); end
            if (!rclk_pos) begin assume ($stable(rinc)); end
        end
        if (!wrst_n || !rrst_n) f_watch_valid <= 0;
        else begin
            if (wclk_pos && winc && !wfull && (wbin == f_watch_addr)) begin
                f_watch_valid <= 1'b1; f_watch_data <= wdata;
            end
            if (rclk_pos && rinc && !rempty && (rbin == f_watch_addr))
                f_watch_valid <= 1'b0;
        end
        if (f_past_valid && wrst_n && rrst_n) begin
            assert ($countones(wptr ^ f_prev_wptr) <= 1);
            assert ($countones(rptr ^ f_prev_rptr) <= 1);
            assert (f_fill <= DEPTH[ADDR_WIDTH:0]);
            if (f_fill == DEPTH[ADDR_WIDTH:0]) assert (wfull);
            if (f_fill == 0)                   assert (rempty);
            if (f_watch_valid && (rbin == f_watch_addr) && !rempty)
                assert (rdata == f_watch_data);
            cover (wfull);
            cover (f_watch_valid && (rbin == f_watch_addr) && !rempty);
        end
    end
endmodule

bind async_fifo async_fifo_props #(
    .DATA_WIDTH(DATA_WIDTH), .ADDR_WIDTH(ADDR_WIDTH)
) u_formal_props (.*);
