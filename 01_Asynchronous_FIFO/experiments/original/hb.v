`timescale 1ns/1ps
module hb; initial forever begin #1 $display("t=%0t full=%b wbin=%b wrst=%b", $time, async_fifo_TB.DUT.full, async_fifo_TB.DUT.wbin, async_fifo_TB.wrst_n); $fflush; end endmodule
