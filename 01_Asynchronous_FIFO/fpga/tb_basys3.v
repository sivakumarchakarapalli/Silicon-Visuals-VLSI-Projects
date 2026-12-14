`timescale 1ns/1ps
// Board-level test of basys3_top: rates from the switches, error injection
// with btnU, reset with btnC. Debounce and display scan are shortened.
module tb_basys3;
    reg         clk = 0;
    reg  [15:0] sw = 0;
    reg         btnC = 0, btnU = 0;
    wire [15:0] led;
    wire [6:0]  seg;
    wire        dp;
    wire [3:0]  an;
    integer errors = 0;

    always #5 clk = ~clk;

    basys3_top #(.DEBOUNCE_BITS(4), .REFRESH_BITS(6)) DUT (
        .clk(clk), .sw(sw), .btnC(btnC), .btnU(btnU),
        .led(led), .seg(seg), .dp(dp), .an(an));

    wire [31:0] checked = DUT.ok_w;
    wire [15:0] errs    = DUT.err_w;

    task check(input cond, input [8*40-1:0] what);
        if (!cond) begin errors = errors + 1; $display("  FAIL: %0s", what); end
        else $display("  ok:   %0s", what);
    endtask

    task run_for(input integer ns_, input [7:0] rates, input [8*24-1:0] name);
        integer c0;
        begin
            sw[7:0] = rates; c0 = checked;
            #(ns_);
            $display("[%0t] %0s: wrate %0d/16, rrate %0d/16 -> %0d words checked, fill %0d, full=%b empty=%b",
                     $time, name, rates[3:0] + 1, rates[7:4] + 1, checked - c0,
                     DUT.wr_count, led[0], led[2]);
        end
    endtask

    integer full_seen = 0, empty_seen = 0;
    always @(posedge DUT.wclk) begin
        if (led[0]) full_seen = full_seen + 1;
        if (led[2]) empty_seen = empty_seen + 1;
    end

    initial begin
        $timeformat(-9, 0, " ns", 0);
        $display("tb_basys3: wclk 100 MHz, rclk 84.7 MHz (MMCM model)");
        sw[15] = 1;
        sw[14:13] = 2'b00;
        wait (DUT.wrst_n && DUT.rrst_n);
        run_for(20000, 8'hFF, "both at full rate");
        check(full_seen > 0, "writer faster than reader: FIFO fills");
        full_seen = 0; empty_seen = 0;
        run_for(20000, 8'hF3, "slow writer");
        check(empty_seen > 0 && full_seen == 0, "slow writer: FIFO runs empty, never full");
        full_seen = 0; empty_seen = 0;
        run_for(20000, 8'h3F, "slow reader");
        check(full_seen > 0, "slow reader: FIFO sits full");
        check(errs == 0 && led[6] == 0, "no data errors so far");
        check(led[4] == 0 && led[5] == 0, "overflow/underflow LEDs off");

        btnU = 1; #400; btnU = 0;                       // inject one bad word
        run_for(10000, 8'hFF, "after btnU");
        check(errs == 1 && led[6] == 1, "btnU injects exactly one error");

        sw[14:13] = 2'b01; #2000;
        check(DUT.shown == 16'd1, "7-seg mode 01 shows the error count");

        btnC = 1; #300;                                 // reset both domains
        check(errs == 0 && led[6] == 0 && DUT.wr_count == 0 && DUT.u_fifo.empty == 1, "btnC clears everything");
        btnC = 0;
        run_for(10000, 8'hFF, "after reset");
        check(errs == 0 && checked > 100, "traffic resumes cleanly");

        if (errors == 0) $display("RESULT: PASS"); else $display("RESULT: FAIL (%0d)", errors);
        $finish;
    end
endmodule
