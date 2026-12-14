`timescale 1ns/1ps
// EXPERIMENT ONLY: same module, but the pointer sent across the clock
// domains is plain BINARY (the *gray signals carry binary here).
// Write side: binary + Gray pointer, registered full / almost_full,
// and a fill count that is never lower than the real fill level.
module afifo_wptr #(
    parameter ADDR_WIDTH  = 3,
    parameter ALMOST_FULL = 6
)(
    input                     wclk,
    input                     wrst_n,
    input                     w_en,
    input      [ADDR_WIDTH:0] wq_rgray,   // read pointer, already synchronised to wclk
    output reg [ADDR_WIDTH:0] wbin,
    output reg [ADDR_WIDTH:0] wgray,
    output reg                full,
    output reg                almost_full,
    output reg [ADDR_WIDTH:0] count,
    output reg                overflow     // sticky: a write was refused
);

    // the two top bits differ, the rest are equal: one lap ahead
    localparam [ADDR_WIDTH:0] TOP2 = 3 << (ADDR_WIDTH-1);

    function [ADDR_WIDTH:0] gray2bin(input [ADDR_WIDTH:0] g);
        integer i;
        begin
            gray2bin = g;   // binary: no conversion
        end
    endfunction

    wire                push       = w_en & ~full;      // full is a flop: no loop
    wire [ADDR_WIDTH:0] wbin_next  = wbin + push;
    wire [ADDR_WIDTH:0] wgray_next = wbin_next;       // binary
    wire [ADDR_WIDTH:0] count_next = wbin_next - gray2bin(wq_rgray);

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin        <= 0;
            wgray       <= 0;
            full        <= 1'b0;
            almost_full <= (ALMOST_FULL == 0);
            count       <= 0;
            overflow    <= 1'b0;
        end else begin
            wbin        <= wbin_next;
            wgray       <= wgray_next;
            full        <= (count_next == (1 << ADDR_WIDTH));
            almost_full <= (count_next >= ALMOST_FULL);
            count       <= count_next;
            if (w_en && full)
                overflow <= 1'b1;
        end
    end

endmodule
