`timescale 1ns/1ps
// Reset bridge: asserts asynchronously, releases synchronously to clk,
// so no flop in the domain sees reset removed close to a clock edge.
module reset_sync #(
    parameter STAGES = 2
)(
    input  clk,
    input  arst_n,
    output rst_n
);

    (* ASYNC_REG = "TRUE" *) reg [STAGES-1:0] r;

    always @(posedge clk or negedge arst_n) begin
        if (!arst_n)
            r <= 0;
        else
            r <= {r[STAGES-2:0], 1'b1};
    end

    assign rst_n = r[STAGES-1];

endmodule
