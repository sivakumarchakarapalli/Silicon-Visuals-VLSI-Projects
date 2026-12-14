`timescale 1ns/1ps
// Watches the original design: logs every write and stops if `full` toggles
// many times without simulation time advancing (a zero-delay loop).
// Depending on how Icarus schedules the loop, the toggles may not reach this
// block at all; run_sim.sh therefore also has a wall-clock timeout.
module probe;
  integer n = 0; time last = 0;
  initial $timeformat(-9, 0, " ns", 0);
  always @(async_fifo_TB.DUT.full) begin
    if ($time != last) begin n = 0; last = $time; end
    n = n + 1;
    if (n < 5) begin
      $display("t=%t  full=%b  w_en=%b  wbin=%0d  wgray_next=%b  rgray_sync=%b",
               $time, async_fifo_TB.DUT.full, async_fifo_TB.w_en, async_fifo_TB.DUT.wbin,
               async_fifo_TB.DUT.wgray_next, async_fifo_TB.DUT.rgray_sync);
      $fflush;
    end
    if (n == 100000) begin
      $display("full toggled %0d times at t=%t without time advancing: combinational loop", n, $time);
      $fflush; $finish;
    end
  end
  always @(posedge async_fifo_TB.wclk)
    if (async_fifo_TB.DUT.w_en && !async_fifo_TB.DUT.full) begin
      $display("t=%t  write %h into slot %0d", $time, async_fifo_TB.data_in, async_fifo_TB.DUT.wbin[2:0]);
      $fflush;
    end
endmodule
