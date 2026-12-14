`timescale 1ns/1ps
//================ MODULE 6: TESTBENCH (as written) =================
module async_fifo_TB;

    parameter DATA_WIDTH = 8;
    parameter DEPTH = 8;

    reg wclk, rclk;
    reg wrst_n, rrst_n;
    reg w_en, r_en;
    reg [DATA_WIDTH-1:0] data_in;

    wire [DATA_WIDTH-1:0] data_out;
    wire full, empty;

    integer i;

    asynchronous_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH)
    ) DUT (
        .wclk(wclk),
        .wrst_n(wrst_n),
        .rclk(rclk),
        .rrst_n(rrst_n),
        .w_en(w_en),
        .r_en(r_en),
        .data_in(data_in),
        .data_out(data_out),
        .full(full),
        .empty(empty)
    );

    initial wclk = 0;
    always #10 wclk = ~wclk;

    initial rclk = 0;
    always #14 rclk = ~rclk;

    initial begin
        wrst_n = 0;
        rrst_n = 0;
        w_en = 0;
        r_en = 0;
        data_in = 0;

        repeat (5) @(negedge wclk);
        wrst_n = 1;

        repeat (5) @(negedge rclk);
        rrst_n = 1;
    end

    initial begin
        wait (wrst_n && rrst_n);
        repeat (3) @(negedge wclk);

        for (i = 0; i < 8; i = i + 1) begin
            @(negedge wclk);
            if (!full) begin
                w_en = 1;
                data_in = i + 8'h10;
            end else begin
                w_en = 0;
            end
        end

        @(negedge wclk);
        w_en = 0;
    end

    initial begin
        wait (wrst_n && rrst_n);
        repeat (12) @(negedge rclk);

        for (i = 0; i < 8; i = i + 1) begin
            @(negedge rclk);
            if (!empty) begin
                r_en = 1;
                @(posedge rclk);
                #1;
                $display("Read data = %h", data_out);
                r_en = 0;
            end
        end

        #50;
        $display("Testbench completed");
        $finish;
    end

    initial begin
        $dumpfile("async_fifo.vcd");
        $dumpvars(0, async_fifo_TB);
    end

endmodule
