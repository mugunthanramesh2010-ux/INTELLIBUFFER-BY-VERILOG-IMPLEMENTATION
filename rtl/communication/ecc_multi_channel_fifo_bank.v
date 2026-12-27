`timescale 1ns/1ps

module ecc_multi_channel_fifo_bank #(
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
    output wire [INDEX_WIDTH-1:0]        selected_channel,

    output wire [PORTS-1:0]              corrected_error,
    output wire [PORTS-1:0]              uncorrectable_error
);

    wire [PORTS-1:0] channel_valid;
    wire [PORTS-1:0] channel_ready;

    wire [PORTS*DATA_WIDTH-1:0] channel_data;
    wire [PORTS*META_WIDTH-1:0] channel_metadata;
    wire [PORTS-1:0] channel_last;

    genvar channel;

    generate
        for (channel = 0; channel < PORTS; channel = channel + 1) begin : ECC_CHANNELS

            ecc_packet_channel_fifo #(
                .DATA_WIDTH(DATA_WIDTH),
                .META_WIDTH(META_WIDTH),
                .ADDR_WIDTH(ADDR_WIDTH)
            ) channel_fifo (
                .arst_n(arst_n),

                .s_clk(s_clk[channel]),
                .s_valid(s_valid[channel]),
                .s_ready(s_ready[channel]),
                .s_data(s_data[channel*DATA_WIDTH +: DATA_WIDTH]),
                .s_metadata(s_metadata[channel*META_WIDTH +: META_WIDTH]),
                .s_last(s_last[channel]),

                .m_clk(m_clk),
                .m_valid(channel_valid[channel]),
                .m_ready(channel_ready[channel]),
                .m_data(channel_data[channel*DATA_WIDTH +: DATA_WIDTH]),
                .m_metadata(channel_metadata[channel*META_WIDTH +: META_WIDTH]),
                .m_last(channel_last[channel]),

                .fifo_full(fifo_full[channel]),
                .fifo_empty(fifo_empty[channel]),

                .corrected_error(corrected_error[channel]),
                .uncorrectable_error(uncorrectable_error[channel])
            );

        end
    endgenerate

    // Existing Stage 5 arbiter is reused without source modification.
    packet_arbiter #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .INDEX_WIDTH(INDEX_WIDTH)
    ) output_arbiter (
        .clk(m_clk),
        .rst_n(arst_n),
        .arb_mode(arb_mode),

        .channel_valid(channel_valid),
        .channel_ready(channel_ready),
        .channel_data(channel_data),
        .channel_metadata(channel_metadata),
        .channel_last(channel_last),

        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_data(m_data),
        .m_metadata(m_metadata),
        .m_last(m_last),

        .packet_locked(packet_locked),
        .selected_channel(selected_channel)
    );

endmodule
