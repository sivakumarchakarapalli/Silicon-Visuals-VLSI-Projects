`timescale 1ns/1ps
// Random scoreboard test for YOUR asynchronous_fifo (port names unchanged).
// Checks data order, no write into a full FIFO, no read from an empty one.
module tb_orig_random;
    parameter DEPTH = 8;
    reg wclk = 0, rclk = 0, wrst_n = 0, rrst_n = 0, w_en = 0, r_en = 0;
    reg  [7:0] data_in = 0;
    wire [7:0] data_out;
    wire full, empty;
    integer seed = 1, nwords = 20000, errors = 0, n_wr = 0, n_rd = 0, cnt = 0, head = 0, tail = 0;
    integer n_full = 0, n_empty = 0;
    reg [7:0] q [0:65535];
    reg pop_d = 0; reg [7:0] exp_d;

    asynchronous_fifo #(.DATA_WIDTH(8), .DEPTH(DEPTH)) DUT (
        .wclk(wclk), .wrst_n(wrst_n), .rclk(rclk), .rrst_n(rrst_n), .w_en(w_en), .r_en(r_en),
        .data_in(data_in), .data_out(data_out), .full(full), .empty(empty));

    always #5    wclk = ~wclk;
    always #7.13 rclk = ~rclk;

    integer wrate = 50, rrate = 50, left = 0;
    always @(posedge wclk) begin
        if (left == 0) begin wrate = 10 + {$random(seed)} % 91; rrate = 10 + {$random(seed)} % 91; left = 50 + {$random(seed)} % 300; end
        else left = left - 1;
        if (wrst_n && rrst_n) begin
            if (w_en && !full) begin
                if (cnt >= DEPTH) begin errors = errors + 1; $display("ERROR @%0t: write into full FIFO", $time); end
                q[tail] = data_in; tail = (tail + 1) % 65536; cnt = cnt + 1; n_wr = n_wr + 1;
            end
            if (full) n_full = n_full + 1;
        end
        w_en    <= wrst_n && rrst_n && n_wr < nwords && ({$random(seed)} % 100 < wrate);
        data_in <= $random(seed);
    end

    always @(posedge rclk) begin
        if (wrst_n && rrst_n) begin
            if (pop_d && data_out !== exp_d) begin
                errors = errors + 1;
                if (errors < 10) $display("ERROR @%0t: read %h expected %h", $time, data_out, exp_d);
            end
            pop_d = 0;
            if (r_en && !empty) begin
                if (cnt <= 0) begin errors = errors + 1; $display("ERROR @%0t: read from empty FIFO", $time); end
                exp_d = q[head]; head = (head + 1) % 65536; cnt = cnt - 1; n_rd = n_rd + 1; pop_d = 1;
            end
            if (empty) n_empty = n_empty + 1;
        end
        r_en <= wrst_n && rrst_n && ({$random(seed)} % 100 < rrate);
    end

    initial begin
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        if (!$value$plusargs("N=%d", nwords)) nwords = 20000;
        #33 wrst_n = 1; rrst_n = 1;
        wait (n_rd == nwords);
        #100;
        $display("your FIFO with the one-line fix: %0d words written, %0d read, cycles full %0d, empty %0d",
                 n_wr, n_rd, n_full, n_empty);
        if (errors == 0) $display("RESULT: PASS"); else $display("RESULT: FAIL (%0d errors)", errors);
        $finish;
    end
    initial begin #100_000_000; $display("RESULT: FAIL (timeout)"); $finish; end
endmodule
