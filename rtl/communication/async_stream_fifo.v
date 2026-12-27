`timescale 1ns/1ps

module async_stream_fifo #(
    parameter DATA_WIDTH = 32,
    parameter META_WIDTH = 8,
    parameter ADDR_WIDTH = 4
)(
    input  wire                    arst_n,

    // Write-domain stream interface
    input  wire                    s_clk,
    input  wire                    s_valid,
    output wire                    s_ready,
    input  wire [DATA_WIDTH-1:0]   s_data,
    input  wire [META_WIDTH-1:0]   s_metadata,
    input  wire                    s_last,

    // Read-domain stream interface
    input  wire                    m_clk,
    output wire                    m_valid,
    input  wire                    m_ready,
    output wire [DATA_WIDTH-1:0]   m_data,
    output wire [META_WIDTH-1:0]   m_metadata,
    output wire                    m_last,

    // FIFO status
    output wire                    fifo_full,
    output wire                    fifo_empty
);

    localparam WORD_WIDTH = DATA_WIDTH + META_WIDTH + 1;

    wire [WORD_WIDTH-1:0] fifo_write_data;
    wire [WORD_WIDTH-1:0] fifo_read_data;

    assign fifo_write_data = {s_last, s_metadata, s_data};

    assign m_data     = fifo_read_data[DATA_WIDTH-1:0];

    assign m_metadata =
        fifo_read_data[DATA_WIDTH +: META_WIDTH];

    assign m_last =
        fifo_read_data[WORD_WIDTH-1];

    async_fifo #(
        .DATA_WIDTH(WORD_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) stream_storage (
        .arst_n(arst_n),

        .wr_clk(s_clk),
        .wr_valid(s_valid),
        .wr_ready(s_ready),
        .wr_data(fifo_write_data),
        .wr_full(fifo_full),

        .rd_clk(m_clk),
        .rd_valid(m_valid),
        .rd_ready(m_ready),
        .rd_data(fifo_read_data),
        .rd_empty(fifo_empty)
    );

endmodule
