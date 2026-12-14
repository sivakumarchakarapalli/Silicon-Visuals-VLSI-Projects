`timescale 1ns/1ps
// EXPERIMENT ONLY: same module, but the pointer sent across the clock
// domains is plain BINARY (the *gray signals carry binary here).
// Read side: binary + Gray pointer, registered empty / almost_empty,
// and a fill count that is never higher than the real fill level.
module afifo_rptr #(
    parameter ADDR_WIDTH   = 3,
    parameter ALMOST_EMPTY = 2
)(
    input                     rclk,
    input                     rrst_n,
    input                     r_en,
    input      [ADDR_WIDTH:0] rq_wgray,   // write pointer, already synchronised to rclk
    output reg [ADDR_WIDTH:0] rbin,
    output reg [ADDR_WIDTH:0] rgray,
    output reg                empty,
    output reg                almost_empty,
    output reg [ADDR_WIDTH:0] count,
    output reg                underflow,   // sticky: a read was refused
    output                    pop
);

    function [ADDR_WIDTH:0] gray2bin(input [ADDR_WIDTH:0] g);
        integer i;
        begin
            gray2bin = g;   // binary: no conversion
        end
    endfunction

    assign pop = r_en & ~empty;                          // empty is a flop
    wire [ADDR_WIDTH:0] rbin_next  = rbin + pop;
    wire [ADDR_WIDTH:0] rgray_next = rbin_next;       // binary
    wire [ADDR_WIDTH:0] count_next = gray2bin(rq_wgray) - rbin_next;

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin         <= 0;
            rgray        <= 0;
            empty        <= 1'b1;
            almost_empty <= 1'b1;
            count        <= 0;
            underflow    <= 1'b0;
        end else begin
            rbin         <= rbin_next;
            rgray        <= rgray_next;
            empty        <= (rgray_next == rq_wgray);
            almost_empty <= (count_next <= ALMOST_EMPTY);
            count        <= count_next;
            if (r_en && empty)
                underflow <= 1'b1;
        end
    end

endmodule
