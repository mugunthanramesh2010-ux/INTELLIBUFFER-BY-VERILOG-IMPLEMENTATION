`timescale 1ns/1ps

module async_fifo #(
    parameter DATA_WIDTH = 41,
    parameter ADDR_WIDTH = 4
)(
    input  wire                  arst_n,

    input  wire                  wr_clk,
    input  wire                  wr_valid,
    output wire                  wr_ready,
    input  wire [DATA_WIDTH-1:0] wr_data,
    output wire                  wr_full,

    input  wire                  rd_clk,
    output wire                  rd_valid,
    input  wire                  rd_ready,
    output wire [DATA_WIDTH-1:0] rd_data,
    output wire                  rd_empty
);

    localparam PTR_WIDTH = ADDR_WIDTH + 1;
    localparam DEPTH = (1 << ADDR_WIDTH);

    reg [DATA_WIDTH-1:0] memory [0:DEPTH-1];

    reg [PTR_WIDTH-1:0] wr_binary;
    reg [PTR_WIDTH-1:0] wr_gray;

    reg [PTR_WIDTH-1:0] rd_binary;
    reg [PTR_WIDTH-1:0] rd_gray;

    wire [PTR_WIDTH-1:0] rd_gray_sync;
    wire [PTR_WIDTH-1:0] wr_gray_sync;

    wire wr_reset_n;
    wire rd_reset_n;

    reg wr_full_reg;
    reg rd_empty_reg;

    wire wr_fire;
    wire rd_fire;

    wire [PTR_WIDTH-1:0] wr_binary_next;
    wire [PTR_WIDTH-1:0] wr_gray_next;

    wire [PTR_WIDTH-1:0] rd_binary_next;
    wire [PTR_WIDTH-1:0] rd_gray_next;

    wire wr_full_next;
    wire rd_empty_next;

    // --------------------------------------------------------
    // LOCAL RESET SYNCHRONIZATION
    // --------------------------------------------------------

    reset_sync wr_reset_generator (
        .clk(wr_clk),
        .arst_n(arst_n),
        .srst_n(wr_reset_n)
    );

    reset_sync rd_reset_generator (
        .clk(rd_clk),
        .arst_n(arst_n),
        .srst_n(rd_reset_n)
    );

    // --------------------------------------------------------
    // GRAY POINTER CLOCK-DOMAIN CROSSING
    // --------------------------------------------------------

    cdc_sync #(
        .WIDTH(PTR_WIDTH)
    ) read_pointer_synchronizer (
        .clk(wr_clk),
        .rst_n(wr_reset_n),
        .async_in(rd_gray),
        .sync_out(rd_gray_sync)
    );

    cdc_sync #(
        .WIDTH(PTR_WIDTH)
    ) write_pointer_synchronizer (
        .clk(rd_clk),
        .rst_n(rd_reset_n),
        .async_in(wr_gray),
        .sync_out(wr_gray_sync)
    );

    // --------------------------------------------------------
    // WRITE CONTROL
    // --------------------------------------------------------

    assign wr_ready = ~wr_full_reg && wr_reset_n;
    assign wr_full  = wr_full_reg;

    assign wr_fire = wr_valid && wr_ready && wr_reset_n;

    assign wr_binary_next = wr_binary + wr_fire;

    assign wr_gray_next =
        (wr_binary_next >> 1) ^ wr_binary_next;

    assign wr_full_next =
        (wr_gray_next ==
         {~rd_gray_sync[PTR_WIDTH-1:PTR_WIDTH-2],
           rd_gray_sync[PTR_WIDTH-3:0]});

    always @(posedge wr_clk or negedge wr_reset_n) begin
        if (!wr_reset_n) begin
            wr_binary   <= {PTR_WIDTH{1'b0}};
            wr_gray     <= {PTR_WIDTH{1'b0}};
            wr_full_reg <= 1'b0;
        end
        else begin
            wr_binary   <= wr_binary_next;
            wr_gray     <= wr_gray_next;
            wr_full_reg <= wr_full_next;
        end
    end

    // --------------------------------------------------------
    // MEMORY WRITE
    // Separate from asynchronous-reset pointer logic.
    // Memory contents are intentionally not reset.
    // --------------------------------------------------------

    always @(posedge wr_clk) begin
        if (wr_fire) begin
            memory[wr_binary[ADDR_WIDTH-1:0]] <= wr_data;
        end
    end

    // --------------------------------------------------------
    // READ CONTROL
    // --------------------------------------------------------

    assign rd_valid = ~rd_empty_reg && rd_reset_n;
    assign rd_empty = rd_empty_reg;

    assign rd_fire = rd_valid && rd_ready;

    assign rd_binary_next = rd_binary + rd_fire;

    assign rd_gray_next =
        (rd_binary_next >> 1) ^ rd_binary_next;

    assign rd_empty_next = (rd_gray_next == wr_gray_sync);

    // First-word-fall-through read.
    assign rd_data = memory[rd_binary[ADDR_WIDTH-1:0]];

    always @(posedge rd_clk or negedge rd_reset_n) begin
        if (!rd_reset_n) begin
            rd_binary    <= {PTR_WIDTH{1'b0}};
            rd_gray      <= {PTR_WIDTH{1'b0}};
            rd_empty_reg <= 1'b1;
        end
        else begin
            rd_binary    <= rd_binary_next;
            rd_gray      <= rd_gray_next;
            rd_empty_reg <= rd_empty_next;
        end
    end

endmodule
