`timescale 1ns/1ps

//================ MODULE 1: FIFO MEMORY =================
module fifo_memory #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH = 8,
    parameter ADDR_WIDTH = $clog2(DEPTH)
)(
    input wclk,
    input wr_en,
    input [ADDR_WIDTH-1:0] waddr,
    input [DATA_WIDTH-1:0] data_in,
    input [ADDR_WIDTH-1:0] raddr,
    output [DATA_WIDTH-1:0] data_out
);

    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    always @(posedge wclk) begin
        if (wr_en)
            mem[waddr] <= data_in;
    end

    assign data_out = mem[raddr];

endmodule


//================ MODULE 2: WRITE POINTER =================
module write_pointer #(
    parameter ADDR_WIDTH = 3
)(
    input wclk,
    input wrst_n,
    input w_en,
    input full,
    output reg [ADDR_WIDTH:0] wbin,
    output reg [ADDR_WIDTH:0] wgray
);

    wire [ADDR_WIDTH:0] wbin_next;
    wire [ADDR_WIDTH:0] wgray_next;

    assign wbin_next = wbin + (w_en && !full);
    assign wgray_next = (wbin_next >> 1) ^ wbin_next;

    always @(posedge wclk or negedge wrst_n) begin
        if (!wrst_n) begin
            wbin  <= 0;
            wgray <= 0;
        end else begin
            wbin  <= wbin_next;
            wgray <= wgray_next;
        end
    end

endmodule


//================ MODULE 3: READ POINTER =================
module read_pointer #(
    parameter ADDR_WIDTH = 3
)(
    input rclk,
    input rrst_n,
    input r_en,
    input empty,
    output reg [ADDR_WIDTH:0] rbin,
    output reg [ADDR_WIDTH:0] rgray
);

    wire [ADDR_WIDTH:0] rbin_next;
    wire [ADDR_WIDTH:0] rgray_next;

    assign rbin_next = rbin + (r_en && !empty);
    assign rgray_next = (rbin_next >> 1) ^ rbin_next;

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n) begin
            rbin  <= 0;
            rgray <= 0;
        end else begin
            rbin  <= rbin_next;
            rgray <= rgray_next;
        end
    end

endmodule


//================ MODULE 4: POINTER SYNCHRONIZER =================
module pointer_synchronizer #(
    parameter ADDR_WIDTH = 3
)(
    input clk,
    input rst_n,
    input [ADDR_WIDTH:0] gray_in,
    output reg [ADDR_WIDTH:0] gray_out
);

    reg [ADDR_WIDTH:0] sync1;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            sync1    <= 0;
            gray_out <= 0;
        end else begin
            sync1    <= gray_in;
            gray_out <= sync1;
        end
    end

endmodule


//================ MODULE 5: ASYNCHRONOUS FIFO =================
module asynchronous_fifo #(
    parameter DATA_WIDTH = 8,
    parameter DEPTH = 8,
    parameter ADDR_WIDTH = $clog2(DEPTH)
)(
    input wclk,
    input wrst_n,
    input rclk,
    input rrst_n,
    input w_en,
    input r_en,
    input [DATA_WIDTH-1:0] data_in,
    output reg [DATA_WIDTH-1:0] data_out,
    output full,
    output empty
);

    wire [ADDR_WIDTH:0] wbin, wgray;
    wire [ADDR_WIDTH:0] rbin, rgray;
    wire [ADDR_WIDTH:0] rgray_sync, wgray_sync;

    wire [DATA_WIDTH-1:0] mem_data;

    wire [ADDR_WIDTH:0] wbin_next;
    wire [ADDR_WIDTH:0] wgray_next;

    assign wbin_next = wbin + (w_en && !full);
    assign wgray_next = (wbin_next >> 1) ^ wbin_next;

    assign empty = (rgray == wgray_sync);

    assign full = (wgray ==       // minimal fix: compare the CURRENT pointer
                   {~rgray_sync[ADDR_WIDTH:ADDR_WIDTH-1],
                     rgray_sync[ADDR_WIDTH-2:0]});

    write_pointer #(.ADDR_WIDTH(ADDR_WIDTH)) WP (
        .wclk(wclk), .wrst_n(wrst_n),
        .w_en(w_en), .full(full),
        .wbin(wbin), .wgray(wgray)
    );

    read_pointer #(.ADDR_WIDTH(ADDR_WIDTH)) RP (
        .rclk(rclk), .rrst_n(rrst_n),
        .r_en(r_en), .empty(empty),
        .rbin(rbin), .rgray(rgray)
    );

    pointer_synchronizer #(.ADDR_WIDTH(ADDR_WIDTH)) SYNC_R (
        .clk(wclk), .rst_n(wrst_n),
        .gray_in(rgray), .gray_out(rgray_sync)
    );

    pointer_synchronizer #(.ADDR_WIDTH(ADDR_WIDTH)) SYNC_W (
        .clk(rclk), .rst_n(rrst_n),
        .gray_in(wgray), .gray_out(wgray_sync)
    );

    fifo_memory #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) MEM (
        .wclk(wclk),
        .wr_en(w_en && !full),
        .waddr(wbin[ADDR_WIDTH-1:0]),
        .data_in(data_in),
        .raddr(rbin[ADDR_WIDTH-1:0]),
        .data_out(mem_data)
    );

    always @(posedge rclk or negedge rrst_n) begin
        if (!rrst_n)
            data_out <= 0;
        else if (r_en && !empty)
            data_out <= mem_data;
    end

endmodule
