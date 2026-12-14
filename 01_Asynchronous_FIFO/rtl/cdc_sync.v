`timescale 1ns/1ps
// N-flop synchroniser for a bus whose value changes by at most one bit at a time
// (a Gray-code pointer). Never use it for a plain binary bus.
//
// Simulation only: compile with -DCDC_RANDOM to model metastability. When d
// changed less than META_WINDOW ns before the sampling edge, every bit that
// changed resolves to its old or its new value at random, like a real flop
// that went metastable. Synthesis never sees this code.
`ifndef META_WINDOW
`define META_WINDOW 1.0
`endif
module cdc_sync #(
    parameter WIDTH  = 4,
    parameter STAGES = 2          // 2 or more
)(
    input              clk,
    input              rst_n,
    input  [WIDTH-1:0] d,
    output [WIDTH-1:0] q
);

    (* ASYNC_REG = "TRUE" *) reg [WIDTH*STAGES-1:0] chain;
    assign q = chain[WIDTH*STAGES-1 -: WIDTH];

`ifdef CDC_RANDOM
    reg [WIDTH-1:0] d_old = 0, d_now = 0, d_s, mask;
    realtime t_chg = -1.0e9;
    integer meta_events = 0;
    always @(d) begin d_old = d_now; d_now = d; t_chg = $realtime; end
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            chain <= 0;
        else begin
            d_s = d;
            if (($realtime - t_chg) < `META_WINDOW && d_old != d) begin
                mask = $random;
                d_s  = (d & mask) | (d_old & ~mask);
                meta_events = meta_events + 1;
            end
            chain <= {chain[0 +: WIDTH*(STAGES-1)], d_s};
        end
    end
`else
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n)
            chain <= 0;
        else
            chain <= {chain[0 +: WIDTH*(STAGES-1)], d};
    end
`endif

endmodule
