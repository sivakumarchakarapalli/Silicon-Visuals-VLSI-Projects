`timescale 1ns/1ps
// Short directed run used for the waveforms in the guide: the same 10:14
// clock ratio as your testbench at twice the speed (10 ns write, 14 ns read),
// DEPTH 8. Fill to full, then drain to empty.
//   iverilog -g2005 -o w tb/tb_wave.v rtl/*.v && vvp w   -> tb_wave.vcd
module tb_wave;
    reg wclk = 0, rclk = 0, wrst_n = 0, rrst_n = 0, w_en = 0, r_en = 0;
    reg  [7:0] wdata = 0;
    wire [7:0] rdata;
    wire full, almost_full, overflow, empty, almost_empty, underflow, rvalid;
    wire [3:0] wr_count, rd_count;
    integer k;

    async_fifo #(.DATA_WIDTH(8), .ADDR_WIDTH(3)) DUT (
        .wclk(wclk), .wrst_n(wrst_n), .w_en(w_en), .wdata(wdata),
        .full(full), .almost_full(almost_full), .wr_count(wr_count), .overflow(overflow),
        .rclk(rclk), .rrst_n(rrst_n), .r_en(r_en), .rdata(rdata), .rvalid(rvalid),
        .empty(empty), .almost_empty(almost_empty), .rd_count(rd_count), .underflow(underflow));

    always #5 wclk = ~wclk;
    always #7 rclk = ~rclk;

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $dumpfile("tb_wave.vcd"); $dumpvars(0, tb_wave);
        #23 wrst_n = 1; rrst_n = 1;
        // writer: 10 back-to-back attempts (the last two hit full)
        @(negedge wclk);
        for (k = 0; k < 10; k = k + 1) begin
            w_en = 1; wdata = 8'hA0 + k;
            @(negedge wclk);
        end
        w_en = 0;
        // reader: start later, read until empty
        repeat (3) @(negedge rclk);
        r_en = 1;
        repeat (11) @(negedge rclk);
        r_en = 0;
        repeat (6) @(negedge rclk);
        $display("overflow=%b underflow=%b", overflow, underflow);
        $finish;
    end
    always @(posedge rclk) if (rvalid) $display("%t: read %h", $time, rdata);
endmodule
