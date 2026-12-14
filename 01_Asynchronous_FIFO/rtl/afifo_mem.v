`timescale 1ns/1ps
// Dual-port storage: write port on wclk, registered read port on rclk.
// The registered read lets Vivado map it to block RAM or LUT RAM.
module afifo_mem #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 3
)(
    input                       wclk,
    input                       we,
    input      [ADDR_WIDTH-1:0] waddr,
    input      [DATA_WIDTH-1:0] wdata,
    input                       rclk,
    input                       re,
    input      [ADDR_WIDTH-1:0] raddr,
    output reg [DATA_WIDTH-1:0] rdata
);

    reg [DATA_WIDTH-1:0] mem [0:(1<<ADDR_WIDTH)-1];

    always @(posedge wclk)
        if (we)
            mem[waddr] <= wdata;

    always @(posedge rclk)
        if (re)
            rdata <= mem[raddr];

endmodule
