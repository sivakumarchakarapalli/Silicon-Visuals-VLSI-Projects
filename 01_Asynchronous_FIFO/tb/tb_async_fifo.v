`timescale 1ns/1ps
// Self-checking random testbench for async_fifo.
//
//   +SEED=n      random seed                       (default 1)
//   +N=n         words to pass through the FIFO    (default 20000)
//   +WPER=ps     write clock period in ps          (default 10000)
//   +RPER=ps     read clock period in ps           (default 14000)
//   +JIT=ps      random jitter added to each half period (default 0)
//   +NOGRAY      skip the Gray/pointer checks (for the binary-pointer experiment)
//   +TRUST       producer/consumer move data based on wr_count/rd_count alone
//                (like a DMA that bursts into the free space); any refused
//                write or read then counts as a lost word
//   +ALLERR      print every error, not just the first 10
//   +VCD         dump tb_async_fifo.vcd
//
// Traffic changes every 64..512 cycles between slow, fast and bursty write
// and read rates, so the FIFO fills and drains many times. Halfway through,
// both resets are pulsed at a random moment. At the end writes stop and the
// reader drains the FIFO.
`ifndef META_WINDOW
`define META_WINDOW 1.0
`endif
module tb_async_fifo;

    parameter DW = 8;
    parameter AW = 3;
    parameter SYNC = 2;
    localparam DEPTH = 1 << AW;
    localparam PW = AW + 1;

    // ---------------- clocks ----------------
    integer wper = 10000, rper = 14000, jit = 0, seed = 1, nwords = 20000;
    reg wclk = 0, rclk = 0;
    integer wj, rj;
    initial forever begin
        wj = (jit > 0) ? ({$random(seed)} % (jit + 1)) : 0;
        #((wper / 2 + wj) / 1000.0) wclk = ~wclk;
    end
    initial begin
        #0.37;                                   // start out of phase
        forever begin
            rj = (jit > 0) ? ({$random(seed)} % (jit + 1)) : 0;
            #((rper / 2 + rj) / 1000.0) rclk = ~rclk;
        end
    end

    // ---------------- DUT ----------------
    reg           wrst_n = 0, rrst_n = 0;
    reg           w_en = 0, r_en = 0;
    reg  [DW-1:0] wdata = 0;
    wire [DW-1:0] rdata;
    wire          full, almost_full, overflow, empty, almost_empty, underflow, rvalid;
    wire [AW:0]   wr_count, rd_count;

    async_fifo #(.DATA_WIDTH(DW), .ADDR_WIDTH(AW), .SYNC_STAGES(SYNC)) DUT (
        .wclk(wclk), .wrst_n(wrst_n), .w_en(w_en), .wdata(wdata),
        .full(full), .almost_full(almost_full), .wr_count(wr_count), .overflow(overflow),
        .rclk(rclk), .rrst_n(rrst_n), .r_en(r_en), .rdata(rdata), .rvalid(rvalid),
        .empty(empty), .almost_empty(almost_empty), .rd_count(rd_count), .underflow(underflow)
    );

    // ---------------- reference model (circular queue) ----------------
    reg [DW-1:0] q [0:65535];
    integer head = 0, tail = 0;                  // tail: next write, head: next read
    integer model_count = 0;
    integer errors = 0;
    integer n_wr = 0, n_rd = 0, n_wr_refused = 0, n_rd_refused = 0;
    integer cyc_full = 0, cyc_empty = 0, cyc_af = 0, cyc_ae = 0;
    integer lat_full = 0, lat_empty = 0, max_lat_full = 0, max_lat_empty = 0;
    integer n_resets = 0, lost_in_reset = 0;
    integer tot_wr_refused = 0, tot_rd_refused = 0;
    reg     in_reset = 1;
    reg     stop_writes = 0;
    reg     trust = 0;

    task fail(input [8*48-1:0] what);
        begin
            errors = errors + 1;
            if (errors <= 10 || $test$plusargs("ALLERR"))
                $display("  ERROR @%0t ns: %0s  (count=%0d wr_count=%0d rd_count=%0d full=%b empty=%b)",
                         $time, what, model_count, wr_count, rd_count, full, empty);
        end
    endtask

    function [PW-1:0] g2b(input [PW-1:0] g);
        integer i;
        begin
            g2b[PW-1] = g[PW-1];
            for (i = PW-2; i >= 0; i = i - 1) g2b[i] = g2b[i+1] ^ g[i];
        end
    endfunction

    function integer ones(input [PW-1:0] v);
        integer i;
        begin ones = 0; for (i = 0; i < PW; i = i + 1) ones = ones + v[i]; end
    endfunction

    // ---------------- traffic ----------------
    integer wrate = 50, rrate = 50, phase_left = 0;
    integer rates [0:5];
    initial begin
        rates[0] = 5; rates[1] = 30; rates[2] = 60; rates[3] = 90; rates[4] = 100; rates[5] = 100;
    end

    always @(posedge wclk) begin
        if (phase_left == 0) begin
            wrate = rates[{$random(seed)} % 6];
            rrate = rates[{$random(seed)} % 6];
            phase_left = 64 + {$random(seed)} % 448;
        end else
            phase_left = phase_left - 1;
        // the driver ignores full on purpose: refused writes are part of the test
        w_en  <= wrst_n && !stop_writes && ({$random(seed)} % 100 < wrate)
                 && (!trust || (DEPTH - wr_count - (w_en && !full)) > 0);
        wdata <= $random(seed);
    end

    always @(posedge rclk)
        r_en <= rrst_n && ({$random(seed)} % 100 < (stop_writes ? 100 : rrate))
                && (!trust || (rd_count - (r_en && !empty)) > 0 || (stop_writes && !empty));

    // ---------------- write-side monitor ----------------
    reg [PW-1:0] wgray_prev, rq_prev;
    always @(posedge wclk) if (wrst_n && !in_reset) begin
        // flags agree with the count, and the count is never below the truth
        if (full !== (wr_count == DEPTH))                fail("full != (wr_count==DEPTH)");
        if (almost_full !== (wr_count >= DEPTH-2))       fail("almost_full wrong");
        if (wr_count > DEPTH)                            fail("wr_count > DEPTH");
        if (wr_count < model_count)                      fail("wr_count below real fill");
        if (overflow !== (n_wr_refused != 0))            fail("overflow flag wrong");
        // full must clear soon after space appears
        if (full && model_count < DEPTH) lat_full = lat_full + 1; else lat_full = 0;
        if (lat_full > max_lat_full) max_lat_full = lat_full;
        if (lat_full > SYNC + 2)                         fail("full stuck after a read");
        if (full) cyc_full = cyc_full + 1;
        if (almost_full) cyc_af = cyc_af + 1;
        if (!$test$plusargs("NOGRAY")) begin
            if (ones(DUT.u_wptr.wgray ^ wgray_prev) > 1)  fail("wgray changed >1 bit");
            if (DUT.u_wptr.wgray !== (DUT.u_wptr.wbin ^ (DUT.u_wptr.wbin >> 1))) fail("wgray != gray(wbin)");
            if (((g2b(DUT.wq_rgray) - g2b(rq_prev)) & {PW{1'b1}}) > DEPTH) fail("synced rptr jumped");
            if (((DUT.u_rptr.rbin - g2b(DUT.wq_rgray)) & {PW{1'b1}}) > DEPTH) fail("synced rptr ahead of source");
        end
        wgray_prev = DUT.u_wptr.wgray;
        rq_prev    = DUT.wq_rgray;
        // the transfer itself
        if (w_en && !full) begin
            if (model_count >= DEPTH)                    fail("write accepted into a full FIFO");
            q[tail] = wdata; tail = (tail + 1) % 65536;
            model_count = model_count + 1; n_wr = n_wr + 1;
        end else if (w_en) begin
            n_wr_refused = n_wr_refused + 1; tot_wr_refused = tot_wr_refused + 1;
            if (trust)                                   fail("word lost: wr_count said there was room");
        end
    end

    // ---------------- read-side monitor ----------------
    reg          pop_d = 0;
    reg [DW-1:0] exp_d;
    reg [PW-1:0] rgray_prev, wq_prev;
    always @(posedge rclk) if (rrst_n && !in_reset) begin
        if (pop_d) begin
            if (!rvalid)                                 fail("rvalid missing");
            else if (rdata !== exp_d) begin
                fail("data mismatch");
                if (errors <= 10) $display("         expected %h got %h", exp_d, rdata);
            end
        end else if (rvalid)                             fail("rvalid without a read");
        if (empty !== (rd_count == 0))                   fail("empty != (rd_count==0)");
        if (almost_empty !== (rd_count <= 2))            fail("almost_empty wrong");
        if (rd_count > model_count)                      fail("rd_count above real fill");
        if (underflow !== (n_rd_refused != 0))           fail("underflow flag wrong");
        if (empty && model_count > 0) lat_empty = lat_empty + 1; else lat_empty = 0;
        if (lat_empty > max_lat_empty) max_lat_empty = lat_empty;
        if (lat_empty > SYNC + 2)                        fail("empty stuck after a write");
        if (empty) cyc_empty = cyc_empty + 1;
        if (almost_empty) cyc_ae = cyc_ae + 1;
        if (!$test$plusargs("NOGRAY")) begin
            if (ones(DUT.u_rptr.rgray ^ rgray_prev) > 1)  fail("rgray changed >1 bit");
            if (DUT.u_rptr.rgray !== (DUT.u_rptr.rbin ^ (DUT.u_rptr.rbin >> 1))) fail("rgray != gray(rbin)");
            if (((g2b(DUT.rq_wgray) - g2b(wq_prev)) & {PW{1'b1}}) > DEPTH) fail("synced wptr jumped");
            if (((DUT.u_wptr.wbin - g2b(DUT.rq_wgray)) & {PW{1'b1}}) > DEPTH) fail("synced wptr ahead of source");
        end
        rgray_prev = DUT.u_rptr.rgray;
        wq_prev    = DUT.rq_wgray;
        pop_d = 0;
        if (r_en && !empty) begin
            if (model_count <= 0)                        fail("read accepted from an empty FIFO");
            exp_d = q[head]; head = (head + 1) % 65536;
            model_count = model_count - 1; n_rd = n_rd + 1; pop_d = 1;
        end else if (r_en) begin
            n_rd_refused = n_rd_refused + 1; tot_rd_refused = tot_rd_refused + 1;
            if (trust && !stop_writes)                   fail("bad read: rd_count said data was there");
        end
    end

    // ---------------- reset sequencing ----------------
    task do_reset;
        begin
            in_reset = 1;
            wrst_n = 0; rrst_n = 0;                    // assert asynchronously, together
            repeat (3) @(posedge wclk);
            repeat (3) @(posedge rclk);
            lost_in_reset = lost_in_reset + model_count;
            head = 0; tail = 0; model_count = 0;
            n_wr_refused = 0; n_rd_refused = 0; pop_d = 0; lat_full = 0; lat_empty = 0;
            wgray_prev = 0; rq_prev = 0; rgray_prev = 0; wq_prev = 0;
            if (full !== 0 || empty !== 1 || wr_count !== 0 || rd_count !== 0 || rvalid !== 0)
                fail("bad state during reset");
            in_reset = 0;
            // Release on each domain's own clock. The domains come out up to a
            // read period apart, and the writer may already push words while
            // the reader is still in reset: the model must see those writes.
            @(negedge wclk) wrst_n = 1;
            @(negedge rclk) rrst_n = 1;
            n_resets = n_resets + 1;
        end
    endtask

    initial begin
        if (!$value$plusargs("SEED=%d", seed))  seed = 1;
        if (!$value$plusargs("N=%d", nwords))   nwords = 20000;
        if (!$value$plusargs("WPER=%d", wper))  wper = 10000;
        if (!$value$plusargs("RPER=%d", rper))  rper = 14000;
        if (!$value$plusargs("JIT=%d", jit))    jit = 0;
        trust = $test$plusargs("TRUST");
        $display("tb_async_fifo: DEPTH=%0d DW=%0d SYNC=%0d  wclk=%0d ps rclk=%0d ps jitter=%0d ps  seed=%0d N=%0d%0s",
                 DEPTH, DW, SYNC, wper, rper, jit, seed, nwords, trust ? "  TRUST" : "");
        do_reset;
        wait (n_rd >= nwords / 2);
        #({$random(seed)} % 997 + 0.123);               // random moment, any phase
        do_reset;                                       // words still inside are dropped
        wait (n_rd >= nwords);
        stop_writes = 1;
        wait (model_count == 0);
        repeat (SYNC + 4) @(posedge rclk);
        if (!empty) fail("not empty after draining");
        repeat (SYNC + 4) @(posedge wclk);
        if (wr_count != 0) fail("wr_count not 0 after draining");

        $display("  words written %0d, read and checked %0d, dropped by the mid-test reset %0d",
                 n_wr, n_rd, lost_in_reset);
        $display("  refused writes (full) %0d, refused reads (empty) %0d, resets %0d",
                 tot_wr_refused, tot_rd_refused, n_resets);
        $display("  cycles full %0d, empty %0d, almost_full %0d, almost_empty %0d, pointer laps %0d",
                 cyc_full, cyc_empty, cyc_af, cyc_ae, n_wr / DEPTH);
        $display("  flag release latency: full %0d wclk, empty %0d rclk (limit %0d)",
                 max_lat_full, max_lat_empty, SYNC + 2);
`ifdef CDC_RANDOM
        $display("  metastable samples modelled: r2w %0d, w2r %0d (window %0.2f ns)",
                 DUT.u_sync_r2w.meta_events, DUT.u_sync_w2r.meta_events, `META_WINDOW);
`endif
        if (errors == 0) $display("RESULT: PASS");
        else             $display("RESULT: FAIL (%0d errors)", errors);
        $finish;
    end

    initial begin                                      // generous: 40 slow cycles per word
        #1;
        #((wper > rper ? wper : rper) / 1000.0 * 40 * (nwords + 100));
        $display("RESULT: FAIL (timeout: no progress, %0d words read)", n_rd);
        $finish;
    end

    initial if ($test$plusargs("VCD")) begin
        $dumpfile("tb_async_fifo.vcd");
        $dumpvars(0, tb_async_fifo);
    end

endmodule
