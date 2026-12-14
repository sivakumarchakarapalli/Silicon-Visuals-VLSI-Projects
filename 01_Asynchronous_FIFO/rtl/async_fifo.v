`timescale 1ns/1ps
// Asynchronous (dual-clock) FIFO, Gray-code pointers, registered flags.
// DEPTH = 2**ADDR_WIDTH. wrst_n / rrst_n must already be synchronised to
// their own clock (see reset_sync.v) and should be asserted together.
//
// Read timing: when r_en && !empty at a rclk edge, rdata holds that word
// after the edge and rvalid is 1 for that one cycle.
module async_fifo #(
    parameter DATA_WIDTH   = 8,
    parameter ADDR_WIDTH   = 3,
    parameter SYNC_STAGES  = 2,
    parameter ALMOST_FULL  = (1 << ADDR_WIDTH) - 2,   // almost_full  when wr_count >= this
    parameter ALMOST_EMPTY = 2                        // almost_empty when rd_count <= this
)(
    // write domain
    input                   wclk,
    input                   wrst_n,
    input                   w_en,
    input  [DATA_WIDTH-1:0] wdata,
    output                  full,
    output                  almost_full,
    output [ADDR_WIDTH:0]   wr_count,
    output                  overflow,
    // read domain
    input                   rclk,
    input                   rrst_n,
    input                   r_en,
    output [DATA_WIDTH-1:0] rdata,
    output reg              rvalid,
    output                  empty,
    output                  almost_empty,
    output [ADDR_WIDTH:0]   rd_count,
    output                  underflow
);

    wire [ADDR_WIDTH:0] wbin, wgray, rbin, rgray;
    wire [ADDR_WIDTH:0] wq_rgray;      // read pointer seen by the write side
    wire [ADDR_WIDTH:0] rq_wgray;      // write pointer seen by the read side
    wire                pop;

    afifo_wptr #(.ADDR_WIDTH(ADDR_WIDTH), .ALMOST_FULL(ALMOST_FULL)) u_wptr (
        .wclk(wclk), .wrst_n(wrst_n), .w_en(w_en), .wq_rgray(wq_rgray),
        .wbin(wbin), .wgray(wgray), .full(full), .almost_full(almost_full),
        .count(wr_count), .overflow(overflow)
    );

    afifo_rptr #(.ADDR_WIDTH(ADDR_WIDTH), .ALMOST_EMPTY(ALMOST_EMPTY)) u_rptr (
        .rclk(rclk), .rrst_n(rrst_n), .r_en(r_en), .rq_wgray(rq_wgray),
        .rbin(rbin), .rgray(rgray), .empty(empty), .almost_empty(almost_empty),
        .count(rd_count), .underflow(underflow), .pop(pop)
    );

    cdc_sync #(.WIDTH(ADDR_WIDTH+1), .STAGES(SYNC_STAGES)) u_sync_r2w (
        .clk(wclk), .rst_n(wrst_n), .d(rgray), .q(wq_rgray)
    );

    cdc_sync #(.WIDTH(ADDR_WIDTH+1), .STAGES(SYNC_STAGES)) u_sync_w2r (
        .clk(rclk), .rst_n(rrst_n), .d(wgray), .q(rq_wgray)
    );

    afifo_mem #(.DATA_WIDTH(DATA_WIDTH), .ADDR_WIDTH(ADDR_WIDTH)) u_mem (
        .wclk(wclk), .we(w_en & ~full), .waddr(wbin[ADDR_WIDTH-1:0]), .wdata(wdata),
        .rclk(rclk), .re(pop), .raddr(rbin[ADDR_WIDTH-1:0]), .rdata(rdata)
    );

    always @(posedge rclk or negedge rrst_n)
        if (!rrst_n)
            rvalid <= 1'b0;
        else
            rvalid <= pop;

endmodule
