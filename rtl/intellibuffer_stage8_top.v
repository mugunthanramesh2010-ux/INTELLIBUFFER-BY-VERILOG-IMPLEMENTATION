// ============================================================
// IntelliBuffer Stage 8 Integrated Top
//
// Stage 7:
//   Buffered unified FIFO system
//   Per-channel burst-managed staging FIFOs
//   ECC-protected asynchronous stream FIFOs
//   Packet arbitration
//
// Stage 8:
//   Per-channel input/output telemetry
//   Actual staging occupancy high-watermarks
//   Throughput snapshots
//   Backpressure and FIFO event counters
//
// Existing Stage 1-7 modules are instantiated unchanged.
// ============================================================

module intellibuffer_stage8_top #(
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

    // Independent input clocks.
    input wire [PORTS-1:0] s_clk,

    // External input streams.
    input wire [PORTS-1:0] s_valid,
    output wire [PORTS-1:0] s_ready,
    input wire [PORTS*DATA_WIDTH-1:0] s_data,
    input wire [PORTS*META_WIDTH-1:0] s_metadata,
    input wire [PORTS-1:0] s_last,

    // Write burst configuration.
    input wire [PORTS-1:0] write_burst_start_valid,
    output wire [PORTS-1:0] write_burst_start_ready,
    output wire [PORTS-1:0] write_burst_start_accept,
    input wire [PORTS*STAGE_OCC_WIDTH-1:0] write_burst_length,
    output wire [PORTS-1:0] write_burst_busy,
    output wire [PORTS-1:0] write_burst_done,
    output wire [PORTS-1:0] write_burst_last,
    output wire [PORTS-1:0] write_burst_config_error,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] write_burst_count,

    // Read burst configuration.
    input wire [PORTS-1:0] read_burst_start_valid,
    output wire [PORTS-1:0] read_burst_start_ready,
    output wire [PORTS-1:0] read_burst_start_accept,
    input wire [PORTS*STAGE_OCC_WIDTH-1:0] read_burst_length,
    output wire [PORTS-1:0] read_burst_busy,
    output wire [PORTS-1:0] read_burst_done,
    output wire [PORTS-1:0] read_burst_last,
    output wire [PORTS-1:0] read_burst_config_error,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] read_burst_count,

    // Staging FIFO status.
    output wire [PORTS-1:0] stage_full,
    output wire [PORTS-1:0] stage_empty,
    output wire [PORTS-1:0] stage_almost_full,
    output wire [PORTS-1:0] stage_almost_empty,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] stage_occupancy,
    output wire [PORTS-1:0] stage_overflow_pulse,
    output wire [PORTS-1:0] stage_underflow_pulse,

    // Existing Stage 7 staging telemetry.
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_active_cycles,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_accepted_writes,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_accepted_reads,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_write_stall_cycles,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_read_stall_cycles,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_rejected_writes,
    output wire [PORTS*COUNTER_WIDTH-1:0] stage_rejected_reads,
    output wire [PORTS*STAGE_OCC_WIDTH-1:0] stage_maximum_occupancy,

    // Common output clock and stream.
    input wire m_clk,
    output wire m_valid,
    input wire m_ready,
    output wire [DATA_WIDTH-1:0] m_data,
    output wire [META_WIDTH-1:0] m_metadata,
    output wire m_last,

    // Arbitration: 0 = round robin, 1 = fixed priority.
    input wire arb_mode,

    // ECC FIFO and arbitration status.
    output wire [PORTS-1:0] ecc_fifo_full,
    output wire [PORTS-1:0] ecc_fifo_empty,
    output wire packet_locked,
    output wire [INDEX_WIDTH-1:0] selected_channel,

    // ECC event indicators.
    output wire [PORTS-1:0] corrected_error,
    output wire [PORTS-1:0] uncorrectable_error,

    // Existing Stage 6 ECC counters.
    output wire [PORTS*COUNTER_WIDTH-1:0] corrected_count,
    output wire [PORTS*COUNTER_WIDTH-1:0] uncorrectable_count,

    // Existing Stage 7 output telemetry.
    output wire [COUNTER_WIDTH-1:0] output_active_cycles,
    output wire [COUNTER_WIDTH-1:0] output_accepted_beats,
    output wire [COUNTER_WIDTH-1:0] output_stall_cycles,
    output wire [COUNTER_WIDTH-1:0] output_rejected_cycles,
    output wire [COUNTER_WIDTH-1:0] completed_packets,

    // --------------------------------------------------------
    // Stage 8 per-channel input telemetry.
    // --------------------------------------------------------
    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_input_accepted_count,

    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_input_stall_cycles,

    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_input_overflow_count,

    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_input_underflow_count,

    // Actual staging FIFO occupancy high-watermark.
    output wire [PORTS*STAGE_OCC_WIDTH-1:0]
        telemetry_occupancy_high_watermark,

    // --------------------------------------------------------
    // Stage 8 per-channel output telemetry.
    // --------------------------------------------------------
    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_output_accepted_count,

    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_output_stall_cycles,

    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_completed_packet_count,

    // Beats accepted in the most recent 1024 local cycles.
    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_input_throughput_1024,

    output wire [PORTS*COUNTER_WIDTH-1:0]
        telemetry_output_throughput_1024,

    // Global output-domain telemetry.
    output wire [COUNTER_WIDTH-1:0]
        telemetry_output_active_cycles,

    output wire [COUNTER_WIDTH-1:0]
        telemetry_output_total_stall_cycles,

    output wire [COUNTER_WIDTH-1:0]
        telemetry_output_total_accepted_beats,

    output wire [COUNTER_WIDTH-1:0]
        telemetry_output_total_packets
);

    // ========================================================
    // STAGE 7: BUFFERED UNIFIED DATAPATH
    // ========================================================

    intellibuffer_buffered_unified_top #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .STAGE_DEPTH(STAGE_DEPTH),
        .STAGE_ADDR_WIDTH(STAGE_ADDR_WIDTH),
        .STAGE_OCC_WIDTH(STAGE_OCC_WIDTH),
        .ECC_ADDR_WIDTH(ECC_ADDR_WIDTH),
        .INDEX_WIDTH(INDEX_WIDTH),
        .COUNTER_WIDTH(COUNTER_WIDTH)
    ) buffered_system (

        .arst_n(arst_n),

        .s_clk(s_clk),

        .s_valid(s_valid),
        .s_ready(s_ready),
        .s_data(s_data),
        .s_metadata(s_metadata),
        .s_last(s_last),

        .write_burst_start_valid(write_burst_start_valid),
        .write_burst_start_ready(write_burst_start_ready),
        .write_burst_start_accept(write_burst_start_accept),
        .write_burst_length(write_burst_length),
        .write_burst_busy(write_burst_busy),
        .write_burst_done(write_burst_done),
        .write_burst_last(write_burst_last),
        .write_burst_config_error(write_burst_config_error),
        .write_burst_count(write_burst_count),

        .read_burst_start_valid(read_burst_start_valid),
        .read_burst_start_ready(read_burst_start_ready),
        .read_burst_start_accept(read_burst_start_accept),
        .read_burst_length(read_burst_length),
        .read_burst_busy(read_burst_busy),
        .read_burst_done(read_burst_done),
        .read_burst_last(read_burst_last),
        .read_burst_config_error(read_burst_config_error),
        .read_burst_count(read_burst_count),

        .stage_full(stage_full),
        .stage_empty(stage_empty),
        .stage_almost_full(stage_almost_full),
        .stage_almost_empty(stage_almost_empty),
        .stage_occupancy(stage_occupancy),
        .stage_overflow_pulse(stage_overflow_pulse),
        .stage_underflow_pulse(stage_underflow_pulse),

        .stage_active_cycles(stage_active_cycles),
        .stage_accepted_writes(stage_accepted_writes),
        .stage_accepted_reads(stage_accepted_reads),
        .stage_write_stall_cycles(stage_write_stall_cycles),
        .stage_read_stall_cycles(stage_read_stall_cycles),
        .stage_rejected_writes(stage_rejected_writes),
        .stage_rejected_reads(stage_rejected_reads),
        .stage_maximum_occupancy(stage_maximum_occupancy),

        .m_clk(m_clk),
        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_data(m_data),
        .m_metadata(m_metadata),
        .m_last(m_last),

        .arb_mode(arb_mode),

        .ecc_fifo_full(ecc_fifo_full),
        .ecc_fifo_empty(ecc_fifo_empty),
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

    // ========================================================
    // STAGE 8: PERFORMANCE AND TELEMETRY OBSERVER
    // ========================================================

    intellibuffer_telemetry #(
        .PORTS(PORTS),
        .STAGE_OCC_WIDTH(STAGE_OCC_WIDTH),
        .COUNTER_WIDTH(COUNTER_WIDTH),
        .INDEX_WIDTH(INDEX_WIDTH)
    ) telemetry (

        .arst_n(arst_n),

        // Input-domain observations.
        .s_clk(s_clk),
        .s_valid(s_valid),
        .s_ready(s_ready),

        .stage_occupancy(stage_occupancy),
        .stage_overflow_pulse(stage_overflow_pulse),
        .stage_underflow_pulse(stage_underflow_pulse),

        // Output-domain observations.
        .m_clk(m_clk),
        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_last(m_last),
        .selected_channel(selected_channel),

        // Input telemetry.
        .input_accepted_count(telemetry_input_accepted_count),
        .input_stall_cycles(telemetry_input_stall_cycles),
        .input_overflow_count(telemetry_input_overflow_count),
        .input_underflow_count(telemetry_input_underflow_count),

        .occupancy_high_watermark(
            telemetry_occupancy_high_watermark
        ),

        // Output telemetry.
        .output_accepted_count(telemetry_output_accepted_count),
        .output_stall_cycles(telemetry_output_stall_cycles),
        .completed_packet_count(telemetry_completed_packet_count),

        .input_throughput_1024(telemetry_input_throughput_1024),
        .output_throughput_1024(telemetry_output_throughput_1024),

        // Global output telemetry.
        .output_active_cycles(telemetry_output_active_cycles),
        .output_total_stall_cycles(telemetry_output_total_stall_cycles),
        .output_total_accepted_beats(telemetry_output_total_accepted_beats),
        .output_total_packets(telemetry_output_total_packets)
    );

endmodule
