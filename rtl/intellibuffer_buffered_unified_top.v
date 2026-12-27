// ============================================================
// IntelliBuffer Buffered Unified Top
// Integrates:
//   Stage 1-3: per-channel burst-managed staging FIFOs
//   Stage 5:   packet arbitration and asynchronous communication
//   Stage 6:   SECDED-protected asynchronous stream FIFOs
//
// Existing Stage 1-6 modules are instantiated without modification.
// Each staging FIFO stores a complete 41-bit stream word:
// {last, metadata, data}
// ============================================================

module intellibuffer_buffered_unified_top #(
    parameter PORTS = 4,
    parameter DATA_WIDTH = 32,
    parameter META_WIDTH = 8,

    parameter STAGE_DEPTH = 16,
    parameter STAGE_ADDR_WIDTH = 4,
    parameter STAGE_OCC_WIDTH = STAGE_ADDR_WIDTH + 1,

    parameter ECC_ADDR_WIDTH = 4,
    parameter INDEX_WIDTH = 2,
    parameter COUNTER_WIDTH = 32
)(
    input wire arst_n,

    // Independent input clock domains.
    input wire [PORTS-1:0] s_clk,

    // External input streams.
    input wire [PORTS-1:0] s_valid,
    output wire [PORTS-1:0] s_ready,
    input wire [PORTS*DATA_WIDTH-1:0] s_data,
    input wire [PORTS*META_WIDTH-1:0] s_metadata,
    input wire [PORTS-1:0] s_last,

    // Per-channel write burst configuration.
    input wire [PORTS-1:0] write_burst_start_valid,
    output wire [PORTS-1:0] write_burst_start_ready,
    output wire [PORTS-1:0] write_burst_start_accept,
    input wire [PORTS*STAGE_OCC_WIDTH-1:0] write_burst_length,
    output wire [PORTS-1:0] write_burst_busy,
    output wire [PORTS-1:0] write_burst_done,
    output wire [PORTS-1:0] write_burst_last,
    output wire [PORTS-1:0] write_burst_config_error,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] write_burst_count,

    // Per-channel read burst configuration.
    input wire [PORTS-1:0] read_burst_start_valid,
    output wire [PORTS-1:0] read_burst_start_ready,
    output wire [PORTS-1:0] read_burst_start_accept,
    input wire [PORTS*STAGE_OCC_WIDTH-1:0] read_burst_length,
    output wire [PORTS-1:0] read_burst_busy,
    output wire [PORTS-1:0] read_burst_done,
    output wire [PORTS-1:0] read_burst_last,
    output wire [PORTS-1:0] read_burst_config_error,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] read_burst_count,

    // Per-channel staging FIFO status.
    output wire [PORTS-1:0] stage_full,
    output wire [PORTS-1:0] stage_empty,
    output wire [PORTS-1:0] stage_almost_full,
    output wire [PORTS-1:0] stage_almost_empty,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] stage_occupancy,
    output wire [PORTS-1:0] stage_overflow_pulse,
    output wire [PORTS-1:0] stage_underflow_pulse,

    // Per-channel staging performance telemetry.
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_active_cycles,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_accepted_writes,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_accepted_reads,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_write_stall_cycles,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_read_stall_cycles,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_rejected_writes,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_rejected_reads,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] stage_maximum_occupancy,

    // Common output clock domain.
    input wire m_clk,
    output wire m_valid,
    input wire m_ready,
    output wire [DATA_WIDTH-1:0] m_data,
    output wire [META_WIDTH-1:0] m_metadata,
    output wire m_last,

    // Arbitration: 0 = round robin, 1 = fixed priority.
    input wire arb_mode,

    // ECC communication status.
    output wire [PORTS-1:0] ecc_fifo_full,
    output wire [PORTS-1:0] ecc_fifo_empty,
    output wire packet_locked,
    output wire [INDEX_WIDTH-1:0] selected_channel,

    // ECC event indicators.
    output wire [PORTS-1:0] corrected_error,
    output wire [PORTS-1:0] uncorrectable_error,

    // Existing Stage 6 per-channel ECC counters.
    output wire [PORTS*COUNTER_WIDTH-1:0] corrected_count,
    output wire [PORTS*COUNTER_WIDTH-1:0] uncorrectable_count,

    // Output-domain telemetry from the existing unified top.
    output wire [COUNTER_WIDTH-1:0] output_active_cycles,
    output wire [COUNTER_WIDTH-1:0] output_accepted_beats,
    output wire [COUNTER_WIDTH-1:0] output_stall_cycles,
    output wire [COUNTER_WIDTH-1:0] output_rejected_cycles,
    output wire [COUNTER_WIDTH-1:0] completed_packets
);

    localparam STREAM_WIDTH = DATA_WIDTH + META_WIDTH + 1;

    // Complete packet words leaving the staging FIFOs.
    wire [PORTS-1:0] staged_read_valid;
    wire [PORTS-1:0] staged_read_ready;

    wire [PORTS*DATA_WIDTH-1:0] ecc_input_data;
    wire [PORTS*META_WIDTH-1:0] ecc_input_metadata;
    wire [PORTS-1:0] ecc_input_last;

    genvar channel;

    generate
        for (channel = 0; channel < PORTS; channel = channel + 1) begin : STAGING_CHANNELS

            wire [STREAM_WIDTH-1:0] stage_read_word;

            intellibuffer_advanced_top #(
                .DATA_WIDTH(STREAM_WIDTH),
                .DEPTH(STAGE_DEPTH),
                .ADDR_WIDTH(STAGE_ADDR_WIDTH),
                .OCC_WIDTH(STAGE_OCC_WIDTH),
                .COUNTER_WIDTH(COUNTER_WIDTH)
            ) staging_fifo (
                .clk(s_clk[channel]),
                .reset(!arst_n),

                .write_burst_start_valid(
                    write_burst_start_valid[channel]
                ),
                .write_burst_length(
                    write_burst_length[
                        channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                    ]
                ),
                .write_burst_start_ready(
                    write_burst_start_ready[channel]
                ),
                .write_burst_start_accept(
                    write_burst_start_accept[channel]
                ),
                .write_burst_busy(write_burst_busy[channel]),
                .write_burst_done(write_burst_done[channel]),
                .write_burst_last(write_burst_last[channel]),
                .write_burst_config_error(
                    write_burst_config_error[channel]
                ),
                .write_burst_count(
                    write_burst_count[
                        channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                    ]
                ),

                .write_valid(s_valid[channel]),
                .write_ready(s_ready[channel]),
                .write_data({
                    s_last[channel],
                    s_metadata[
                        channel*META_WIDTH +: META_WIDTH
                    ],
                    s_data[
                        channel*DATA_WIDTH +: DATA_WIDTH
                    ]
                }),

                .read_burst_start_valid(
                    read_burst_start_valid[channel]
                ),
                .read_burst_length(
                    read_burst_length[
                        channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                    ]
                ),
                .read_burst_start_ready(
                    read_burst_start_ready[channel]
                ),
                .read_burst_start_accept(
                    read_burst_start_accept[channel]
                ),
                .read_burst_busy(read_burst_busy[channel]),
                .read_burst_done(read_burst_done[channel]),
                .read_burst_last(read_burst_last[channel]),
                .read_burst_config_error(
                    read_burst_config_error[channel]
                ),
                .read_burst_count(
                    read_burst_count[
                        channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                    ]
                ),

                .read_valid(staged_read_valid[channel]),
                .read_ready(staged_read_ready[channel]),
                .read_data(stage_read_word),

                .almost_full_threshold(
                    {STAGE_OCC_WIDTH{1'b0}}
                ),
                .almost_empty_threshold(
                    {STAGE_OCC_WIDTH{1'b0}}
                ),

                .full(stage_full[channel]),
                .empty(stage_empty[channel]),
                .almost_full(stage_almost_full[channel]),
                .almost_empty(stage_almost_empty[channel]),
                .occupancy(
                    stage_occupancy[
                        channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                    ]
                ),
                .overflow_pulse(stage_overflow_pulse[channel]),
                .underflow_pulse(stage_underflow_pulse[channel]),

                .active_cycles(
                    stage_active_cycles[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ]
                ),
                .accepted_writes(
                    stage_accepted_writes[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ]
                ),
                .accepted_reads(
                    stage_accepted_reads[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ]
                ),
                .write_stall_cycles(
                    stage_write_stall_cycles[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ]
                ),
                .read_stall_cycles(
                    stage_read_stall_cycles[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ]
                ),
                .rejected_writes(
                    stage_rejected_writes[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ]
                ),
                .rejected_reads(
                    stage_rejected_reads[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ]
                ),
                .maximum_occupancy(
                    stage_maximum_occupancy[
                        channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                    ]
                )
            );

            assign ecc_input_data[
                channel*DATA_WIDTH +: DATA_WIDTH
            ] = stage_read_word[DATA_WIDTH-1:0];

            assign ecc_input_metadata[
                channel*META_WIDTH +: META_WIDTH
            ] = stage_read_word[
                DATA_WIDTH +: META_WIDTH
            ];

            assign ecc_input_last[channel] =
                stage_read_word[STREAM_WIDTH-1];

        end
    endgenerate

    // The existing ECC communication system supplies ready to each
    // staging FIFO's read interface. This creates backpressure through
    // both FIFO layers without bypassing either handshake.
    wire [PORTS-1:0] ecc_input_ready_internal;
    assign staged_read_ready = ecc_input_ready_internal;


    intellibuffer_unified_top #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .ADDR_WIDTH(ECC_ADDR_WIDTH),
        .INDEX_WIDTH(INDEX_WIDTH),
        .COUNTER_WIDTH(COUNTER_WIDTH)
    ) ecc_communication_and_output (
        .arst_n(arst_n),

        .s_clk(s_clk),
        .s_valid(staged_read_valid),
        .s_ready(ecc_input_ready_internal),
        .s_data(ecc_input_data),
        .s_metadata(ecc_input_metadata),
        .s_last(ecc_input_last),

        .m_clk(m_clk),
        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_data(m_data),
        .m_metadata(m_metadata),
        .m_last(m_last),

        .arb_mode(arb_mode),

        .fifo_full(ecc_fifo_full),
        .fifo_empty(ecc_fifo_empty),
        .packet_locked(packet_locked),
        .selected_channel(selected_channel),

        .corrected_error(corrected_error),
        .uncorrectable_error(uncorrectable_error),
        .corrected_count(corrected_count),
        .uncorrectable_count(uncorrectable_count),

        .output_active_cycles(output_active_cycles),
        .output_accepted_beats(output_accepted_beats),
        .output_stall_cycles(output_stall_cycles),
        .output_rejected_cycles(output_rejected_cycles),
        .completed_packets(completed_packets)
    );

endmodule
