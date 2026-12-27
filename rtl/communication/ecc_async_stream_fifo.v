`timescale 1ns/1ps

module ecc_async_stream_fifo #(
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
    output wire                    fifo_empty,

    // ECC event indicators
    output wire                    corrected_error,
    output wire                    uncorrectable_error
);

    localparam STREAM_WIDTH = DATA_WIDTH + META_WIDTH + 1;
    localparam ECC_WIDTH = 48;

    wire [STREAM_WIDTH-1:0] stream_write_data;
    wire [ECC_WIDTH-1:0] encoded_write_data;

    wire [ECC_WIDTH-1:0] encoded_read_data;
    wire [STREAM_WIDTH-1:0] decoded_read_data;

    wire fifo_rd_valid;
    wire fifo_rd_ready;


    wire decoder_error_detected;
    wire decoder_single_corrected;
    wire decoder_uncorrectable;

    // --------------------------------------------------------
    // PACK COMPLETE STREAM WORD
    // --------------------------------------------------------

    assign stream_write_data = {
        s_last,
        s_metadata,
        s_data
    };

    // --------------------------------------------------------
    // SECDED ENCODER
    // 41-BIT STREAM -> 48-BIT CODEWORD
    // --------------------------------------------------------

    secded_41_encoder encoder (
        .data_in(stream_write_data),
        .codeword_out(encoded_write_data)
    );

    // --------------------------------------------------------
    // 48-BIT ASYNCHRONOUS FIFO
    // --------------------------------------------------------

    async_fifo #(
        .DATA_WIDTH(ECC_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) protected_storage (
        .arst_n(arst_n),

        .wr_clk(s_clk),
        .wr_valid(s_valid),
        .wr_ready(s_ready),
        .wr_data(encoded_write_data),
        .wr_full(fifo_full),

        .rd_clk(m_clk),
        .rd_valid(fifo_rd_valid),
        .rd_ready(fifo_rd_ready),
        .rd_data(encoded_read_data),
        .rd_empty(fifo_empty)
    );

    // --------------------------------------------------------
    // SECDED DECODER
    // 48-BIT CODEWORD -> 41-BIT STREAM
    // --------------------------------------------------------

    secded_41_decoder decoder (
        .codeword_in(encoded_read_data),
        .data_out(decoded_read_data),
        .error_detected(decoder_error_detected),
        .single_error_corrected(decoder_single_corrected),
        .uncorrectable_error(decoder_uncorrectable)
    );

    // --------------------------------------------------------
    // OUTPUT VALIDITY AND ERROR HANDLING
    // --------------------------------------------------------

    // Never present an uncorrectable word as valid data.
    assign m_valid =
        fifo_rd_valid && !decoder_uncorrectable;

    // Corrected words wait for downstream acceptance.
    // Uncorrectable words are discarded automatically.
    assign fifo_rd_ready =
        decoder_uncorrectable || m_ready;

    // Event indicators in the read clock domain.
    assign corrected_error =
        fifo_rd_valid &&
        decoder_error_detected &&
        decoder_single_corrected &&
        m_ready &&
        !decoder_uncorrectable;

    assign uncorrectable_error =
        fifo_rd_valid &&
        decoder_error_detected &&
        decoder_uncorrectable;

    // --------------------------------------------------------
    // UNPACK DECODED STREAM WORD
    // --------------------------------------------------------

    assign m_data =
        decoded_read_data[DATA_WIDTH-1:0];

    assign m_metadata =
        decoded_read_data[DATA_WIDTH +: META_WIDTH];

    assign m_last =
        decoded_read_data[STREAM_WIDTH-1];

endmodule
