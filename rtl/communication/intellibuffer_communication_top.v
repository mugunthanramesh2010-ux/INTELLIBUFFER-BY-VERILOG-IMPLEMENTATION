`timescale 1ns/1ps

module intellibuffer_communication_top #(
    parameter PORTS = 4,
    parameter DATA_WIDTH = 32,
    parameter META_WIDTH = 8,
    parameter ADDR_WIDTH = 4,
    parameter INDEX_WIDTH = 2
)(
    input  wire                         arst_n,

    input  wire [PORTS-1:0]              s_clk,
    input  wire [PORTS-1:0]              s_valid,
    output wire [PORTS-1:0]              s_ready,

    input  wire [PORTS*DATA_WIDTH-1:0]   s_data,
    input  wire [PORTS*META_WIDTH-1:0]   s_metadata,
    input  wire [PORTS-1:0]              s_last,

    input  wire                          m_clk,
    output wire                          m_valid,
    input  wire                          m_ready,
    output wire [DATA_WIDTH-1:0]         m_data,
    output wire [META_WIDTH-1:0]         m_metadata,
    output wire                          m_last,

    input  wire                          arb_mode,

    output wire [PORTS-1:0]              fifo_full,
    output wire [PORTS-1:0]              fifo_empty,

    output wire                          packet_locked,
    output wire [INDEX_WIDTH-1:0]        selected_channel
);

    multi_channel_fifo_bank #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .INDEX_WIDTH(INDEX_WIDTH)
    ) communication_bank (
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

        .arb_mode(arb_mode),

        .fifo_full(fifo_full),
        .fifo_empty(fifo_empty),

        .packet_locked(packet_locked),
        .selected_channel(selected_channel)
    );

endmodule
