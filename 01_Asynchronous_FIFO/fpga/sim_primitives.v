`timescale 1ns/1ps
// Simulation-only stand-ins for the two Xilinx primitives used by
// basys3_top (Vivado's own simulator uses the real UNISIM models instead).
module MMCME2_BASE #(
    parameter real CLKIN1_PERIOD    = 10.0,
    parameter real CLKFBOUT_MULT_F  = 5.0,
    parameter real CLKOUT0_DIVIDE_F = 1.0,
    parameter      CLKOUT1_DIVIDE   = 1,
    parameter      DIVCLK_DIVIDE    = 1
)(
    input CLKIN1, CLKFBIN, RST, PWRDWN,
    output CLKFBOUT, CLKFBOUTB,
    output reg CLKOUT0 = 0, output CLKOUT0B,
    output reg CLKOUT1 = 0, output CLKOUT1B,
    output CLKOUT2, CLKOUT2B, CLKOUT3, CLKOUT3B, CLKOUT4, CLKOUT5, CLKOUT6,
    output reg LOCKED = 0
);
    localparam real VCO_PER = CLKIN1_PERIOD * DIVCLK_DIVIDE / CLKFBOUT_MULT_F;
    initial begin #1000 LOCKED = 1; end
    initial begin #3.1 forever #(VCO_PER * CLKOUT0_DIVIDE_F / 2.0) CLKOUT0 = ~CLKOUT0; end
    initial begin #1.0 forever #(VCO_PER * CLKOUT1_DIVIDE   / 2.0) CLKOUT1 = ~CLKOUT1; end
    assign CLKFBOUT = CLKIN1;
    assign {CLKFBOUTB, CLKOUT0B, CLKOUT1B, CLKOUT2, CLKOUT2B, CLKOUT3, CLKOUT3B, CLKOUT4, CLKOUT5, CLKOUT6} = 0;
endmodule

module BUFG (input I, output O);
    assign O = I;
endmodule
