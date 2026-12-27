`timescale 1ns/1ps

module ecc_packet_channel_fifo #(
    parameter DATA_WIDTH = 32,
    parameter META_WIDTH = 8,
    parameter ADDR_WIDTH = 4
)(
    input  wire                   arst_n,

    input  wire                   s_clk,
    input  wire                   s_valid,
    output wire                   s_ready,
    input  wire [DATA_WIDTH-1:0]  s_data,
    input  wire [META_WIDTH-1:0]  s_metadata,
    input  wire                   s_last,

    input  wire                   m_clk,
    output wire                   m_valid,
    input  wire                   m_ready,
    output wire [DATA_WIDTH-1:0]  m_data,
    output wire [META_WIDTH-1:0]  m_metadata,
    output wire                   m_last,

    output wire                   fifo_full,
    output wire                   fifo_empty,

    output wire                   corrected_error,
    output wire                   uncorrectable_error
);

    generate
        if ((DATA_WIDTH + META_WIDTH + 1) != 41) begin : INVALID_WIDTH
            initial begin
                $error(
                    "SECDED stream width must be exactly 41 bits."
                );
            end
        end
    endgenerate

    ecc_async_stream_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) protected_stream_fifo (
        .arst_n(arst_n),

        .s_clk(s_clk),
        .s_valid(s_valid),
        .s_ready(s_ready),
        .s_data(s_data),
        .s_metadata(s_metadata),
        .s_last(s_last),

        .m_clk(m_clk),
        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_data(m_data),
        .m_metadata(m_metadata),
        .m_last(m_last),

        .fifo_full(fifo_full),
        .fifo_empty(fifo_empty),

        .corrected_error(corrected_error),
        .uncorrectable_error(uncorrectable_error)
    );

endmodule
