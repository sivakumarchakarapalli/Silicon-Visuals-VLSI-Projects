`timescale 1ns/1ps
// =====================================================================
// basys3_top: async FIFO stress test on a Basys3 (XC7A35T)
//
//   An MMCM makes two clocks from the 100 MHz oscillator:
//     wclk = 100.0 MHz (CLKOUT1)   producer writes a counting sequence
//     rclk =  84.7 MHz (CLKOUT0)   consumer reads and checks the sequence
//   The FIFO (16 x 16 bit) is the only path from wclk to rclk; the two
//   counters going back to the display use the same Gray-code trick.
//
//   sw[3:0]   write rate (n+1)/16 of wclk cycles
//   sw[7:4]   read rate  (n+1)/16 of rclk cycles
//   sw[14:13] display: 00 words checked [31:16] · 01 error count
//                      10 wr_count (fill seen by writer) · 11 words checked [15:0]
//   sw[15]    run
//   btnC      reset (both domains)
//   btnU      inject one bad word (the checker must count exactly 1 error)
//   led[0..7] full, almost_full, empty, almost_empty, overflow,
//             underflow, error seen, heartbeat (blinks while data flows)
//   led[15:8] fill-level bar (wr_count / 2)
// =====================================================================
module basys3_top #(
    parameter DEBOUNCE_BITS = 20,           // 2^20 cycles ~ 10 ms at 100 MHz
    parameter REFRESH_BITS  = 18            // 7-segment scan
)(
    input  wire        clk,                 // 100 MHz, pin W5
    input  wire [15:0] sw,
    input  wire        btnC, btnU,
    output wire [15:0] led,
    output wire [6:0]  seg,
    output wire        dp,
    output wire [3:0]  an
);

    // ---------------- clocks ----------------
    wire clkfb, clk0, clk1, locked, rclk, wclk;
    MMCME2_BASE #(
        .CLKIN1_PERIOD   (10.0),
        .CLKFBOUT_MULT_F (9.0),             // VCO = 900 MHz
        .CLKOUT0_DIVIDE_F(10.625),          // 84.71 MHz (fractional divide)
        .CLKOUT1_DIVIDE  (9),               // 100 MHz
        .DIVCLK_DIVIDE   (1)
    ) u_mmcm (
        .CLKIN1(clk), .CLKFBIN(clkfb), .CLKFBOUT(clkfb),
        .CLKOUT0(clk0), .CLKOUT1(clk1), .LOCKED(locked),
        .RST(1'b0), .PWRDWN(1'b0),
        .CLKFBOUTB(), .CLKOUT0B(), .CLKOUT1B(), .CLKOUT2(), .CLKOUT2B(),
        .CLKOUT3(), .CLKOUT3B(), .CLKOUT4(), .CLKOUT5(), .CLKOUT6()
    );
    BUFG u_bufg_r (.I(clk0), .O(rclk));
    BUFG u_bufg_w (.I(clk1), .O(wclk));

    // ---------------- resets: async assert, sync release per domain ----------------
    wire arst_n = locked & ~btnC;
    wire wrst_n, rrst_n;
    reset_sync u_wrst (.clk(wclk), .arst_n(arst_n), .rst_n(wrst_n));
    reset_sync u_rrst (.clk(rclk), .arst_n(arst_n), .rst_n(rrst_n));

    // ---------------- switches into each domain (slow, quasi-static) ----------------
    wire [7:0] sw_w, sw_r;
    cdc_sync #(.WIDTH(8), .STAGES(2)) u_sw_w (.clk(wclk), .rst_n(wrst_n), .d({sw[15], sw[14:13], 1'b0, sw[3:0]}), .q(sw_w));
    cdc_sync #(.WIDTH(8), .STAGES(2)) u_sw_r (.clk(rclk), .rst_n(rrst_n), .d({sw[15], 3'b0, sw[7:4]}),          .q(sw_r));
    wire       run_w = sw_w[7], run_r = sw_r[7];
    wire [1:0] mode  = sw_w[6:5];

    wire inject;
    btn_pulse #(.N(DEBOUNCE_BITS)) u_btnu (.clk(wclk), .btn(btnU), .pulse(inject));

    // ---------------- the FIFO ----------------
    wire        full, almost_full, overflow, empty, almost_empty, underflow, rvalid;
    wire [4:0]  wr_count, rd_count;
    wire [15:0] rdata;
    reg  [15:0] wseq;
    reg         w_en, r_en, corrupt;

    async_fifo #(.DATA_WIDTH(16), .ADDR_WIDTH(4), .SYNC_STAGES(2),
                 .ALMOST_FULL(12), .ALMOST_EMPTY(3)) u_fifo (
        .wclk(wclk), .wrst_n(wrst_n), .w_en(w_en), .wdata(wseq ^ {15'd0, corrupt}),
        .full(full), .almost_full(almost_full), .wr_count(wr_count), .overflow(overflow),
        .rclk(rclk), .rrst_n(rrst_n), .r_en(r_en), .rdata(rdata), .rvalid(rvalid),
        .empty(empty), .almost_empty(almost_empty), .rd_count(rd_count), .underflow(underflow)
    );

    // ---------------- producer (wclk) ----------------
    reg [15:0] lfsr_w;
    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            lfsr_w <= 16'hACE1; wseq <= 0; corrupt <= 1'b0;
        end else begin
            lfsr_w <= {lfsr_w[14:0], lfsr_w[15] ^ lfsr_w[13] ^ lfsr_w[12] ^ lfsr_w[10]};
            if (inject) corrupt <= 1'b1;
            if (w_en && !full) begin
                wseq    <= wseq + 1'b1;
                corrupt <= 1'b0;            // only one word carries the error
            end
        end
    end
    always @(*) w_en = run_w && (lfsr_w[3:0] <= sw_w[3:0]) && !full;

    // ---------------- consumer + checker (rclk) ----------------
    reg [15:0] lfsr_r, rexp;
    reg [31:0] ok_cnt;
    reg [15:0] err_cnt;
    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            lfsr_r <= 16'h1D2B; rexp <= 0; ok_cnt <= 0; err_cnt <= 0;
        end else begin
            lfsr_r <= {lfsr_r[14:0], lfsr_r[15] ^ lfsr_r[13] ^ lfsr_r[12] ^ lfsr_r[10]};
            if (rvalid) begin
                rexp   <= rexp + 1'b1;              // the sequence continues past a bad word
                ok_cnt <= ok_cnt + 1'b1;
                if (rdata != rexp) err_cnt <= err_cnt + 1'b1;
            end
        end
    end
    always @(*) r_en = run_r && (lfsr_r[3:0] <= sw_r[3:0]) && !empty;

    // ---------------- counters back to the display domain (wclk) ----------------
    // Each counter moves by at most 1 per rclk, so its Gray form changes one
    // bit at a time and can cross with a plain synchroniser, like the pointers.
    reg  [31:0] ok_gray;
    reg  [15:0] err_gray;
    always @(posedge rclk or negedge rrst_n)
        if (!rrst_n) begin ok_gray <= 0; err_gray <= 0; end
        else begin ok_gray <= ok_cnt ^ (ok_cnt >> 1); err_gray <= err_cnt ^ (err_cnt >> 1); end

    wire [31:0] ok_gray_w;
    wire [15:0] err_gray_w;
    cdc_sync #(.WIDTH(32), .STAGES(2)) u_ok_sync  (.clk(wclk), .rst_n(wrst_n), .d(ok_gray),  .q(ok_gray_w));
    cdc_sync #(.WIDTH(16), .STAGES(2)) u_err_sync (.clk(wclk), .rst_n(wrst_n), .d(err_gray), .q(err_gray_w));

    reg [31:0] ok_w;
    reg [15:0] err_w;
    integer i;
    always @(*) begin
        ok_w[31] = ok_gray_w[31];
        for (i = 30; i >= 0; i = i - 1) ok_w[i] = ok_w[i+1] ^ ok_gray_w[i];
        err_w[15] = err_gray_w[15];
        for (i = 14; i >= 0; i = i - 1) err_w[i] = err_w[i+1] ^ err_gray_w[i];
    end

    // rd-side flags shown on LEDs (slow human-speed outputs, cross as plain bits)
    wire [2:0] rflags_w;
    cdc_sync #(.WIDTH(3), .STAGES(2)) u_rf (.clk(wclk), .rst_n(wrst_n),
        .d({underflow, almost_empty, empty}), .q(rflags_w));

    // ---------------- display ----------------
    reg [15:0] shown;
    always @(*) begin
        case (mode)
            2'd0:    shown = ok_w[31:16];
            2'd1:    shown = err_w;
            2'd2:    shown = {11'd0, wr_count};
            default: shown = ok_w[15:0];
        endcase
    end
    sevenseg_4 #(.REFRESH_BITS(REFRESH_BITS)) u_7seg (
        .clk(wclk), .reset(~wrst_n), .value(shown), .seg(seg), .an(an));
    assign dp = 1'b1;

    reg [7:0] bar;
    always @(*) begin
        for (i = 0; i < 8; i = i + 1) bar[i] = (wr_count > 2*i);
    end
    assign led = {bar, ok_w[24], (err_w != 0), rflags_w[2], overflow,
                  rflags_w[1], rflags_w[0], almost_full, full};

endmodule


// ---------------------------------------------------------------------
// btn_pulse: 2-flop synchroniser, counter debouncer, 1-cycle pulse on press
// ---------------------------------------------------------------------
module btn_pulse #(parameter N = 20) (
    input  wire clk,
    input  wire btn,
    output reg  pulse
);
    reg       s0 = 0, s1 = 0, stable = 0;
    reg [N-1:0] cnt = 0;
    always @(posedge clk) begin
        s0 <= btn; s1 <= s0;
        pulse <= 1'b0;
        if (s1 == stable) cnt <= 0;
        else begin
            cnt <= cnt + 1'b1;
            if (&cnt) begin                 // input held for 2^N cycles
                stable <= s1;
                pulse  <= s1;               // pulse on press, not on release
            end
        end
    end
endmodule


// ---------------------------------------------------------------------
// sevenseg_4: shows a 16-bit value as 4 hex digits (Basys3, active low)
// ---------------------------------------------------------------------
module sevenseg_4 #(parameter REFRESH_BITS = 18) (
    input  wire        clk, reset,
    input  wire [15:0] value,
    output reg  [6:0]  seg,
    output reg  [3:0]  an
);
    reg [REFRESH_BITS-1:0] refresh;        // 100 MHz / 2^16 per digit ~ 1.5 kHz
    always @(posedge clk) refresh <= reset ? 0 : refresh + 1'b1;
    wire [1:0] digit = refresh[REFRESH_BITS-1 -: 2];

    reg [3:0] nib;
    always @(*) begin
        case (digit)
            2'd0: begin an = 4'b1110; nib = value[ 3: 0]; end
            2'd1: begin an = 4'b1101; nib = value[ 7: 4]; end
            2'd2: begin an = 4'b1011; nib = value[11: 8]; end
            default: begin an = 4'b0111; nib = value[15:12]; end
        endcase
        case (nib)                          //  gfedcba  (0 = segment on)
            4'h0: seg = 7'b1000000;  4'h1: seg = 7'b1111001;
            4'h2: seg = 7'b0100100;  4'h3: seg = 7'b0110000;
            4'h4: seg = 7'b0011001;  4'h5: seg = 7'b0010010;
            4'h6: seg = 7'b0000010;  4'h7: seg = 7'b1111000;
            4'h8: seg = 7'b0000000;  4'h9: seg = 7'b0010000;
            4'hA: seg = 7'b0001000;  4'hB: seg = 7'b0000011;
            4'hC: seg = 7'b1000110;  4'hD: seg = 7'b0100001;
            4'hE: seg = 7'b0000110;  default: seg = 7'b0001110;  // F
        endcase
    end
endmodule
