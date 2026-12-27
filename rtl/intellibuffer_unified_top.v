`timescale 1ns/1ps

module intellibuffer_unified_top #(
    parameter PORTS = 4,
    parameter DATA_WIDTH = 32,
    parameter META_WIDTH = 8,
    parameter ADDR_WIDTH = 4,
    parameter INDEX_WIDTH = 2,
    parameter COUNTER_WIDTH = 32
)(
    input  wire                         arst_n,

    // Independent input clock domains.
    input  wire [PORTS-1:0]             s_clk,
    input  wire [PORTS-1:0]             s_valid,
    output wire [PORTS-1:0]             s_ready,
    input  wire [PORTS*DATA_WIDTH-1:0]  s_data,
    input  wire [PORTS*META_WIDTH-1:0]  s_metadata,
    input  wire [PORTS-1:0]             s_last,

    // Common output clock domain.
    input  wire                         m_clk,
    output wire                         m_valid,
    input  wire                         m_ready,
    output wire [DATA_WIDTH-1:0]        m_data,
    output wire [META_WIDTH-1:0]        m_metadata,
    output wire                         m_last,

    // Arbitration mode: 0 = round robin, 1 = fixed priority.
    input  wire                         arb_mode,

    // FIFO and arbitration status.
    output wire [PORTS-1:0]             fifo_full,
    output wire [PORTS-1:0]             fifo_empty,
    output wire                         packet_locked,
    output wire [INDEX_WIDTH-1:0]       selected_channel,

    // ECC event indicators.
    output wire [PORTS-1:0]             corrected_error,
    output wire [PORTS-1:0]             uncorrectable_error,

    // Existing Stage 6 per-channel ECC counters.
    output wire [PORTS*COUNTER_WIDTH-1:0] corrected_count,
    output wire [PORTS*COUNTER_WIDTH-1:0] uncorrectable_count,

    // Output-domain performance telemetry.
    output wire [COUNTER_WIDTH-1:0]     output_active_cycles,
    output wire [COUNTER_WIDTH-1:0]     output_accepted_beats,
    output wire [COUNTER_WIDTH-1:0]     output_stall_cycles,
    output wire [COUNTER_WIDTH-1:0]     output_rejected_cycles,

    // Packet telemetry.
    output reg [COUNTER_WIDTH-1:0]      completed_packets
);

    // ---------------------------------------------------------
    // ECC-PROTECTED FOUR-CHANNEL COMMUNICATION SYSTEM
    // Stage 5 and Stage 6 modules remain unchanged.
    // ---------------------------------------------------------

    intellibuffer_ecc_communication_top #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .INDEX_WIDTH(INDEX_WIDTH),
        .COUNTER_WIDTH(COUNTER_WIDTH)
    ) ecc_communication (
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
        .selected_channel(selected_channel),

        .corrected_error(corrected_error),
        .uncorrectable_error(uncorrectable_error),

        .corrected_count(corrected_count),
        .uncorrectable_count(uncorrectable_count)
    );

    // ---------------------------------------------------------
    // OUTPUT-DOMAIN PERFORMANCE MONITOR
    //
    // The existing monitor is reused only for the output
    // stream. Its write-side counters are intentionally not
    // connected to asynchronous input-domain handshakes.
    // ---------------------------------------------------------

    wire [COUNTER_WIDTH-1:0] unused_accepted_writes;
    wire [COUNTER_WIDTH-1:0] unused_write_stalls;
    wire [COUNTER_WIDTH-1:0] unused_rejected_writes;
    wire [0:0] unused_maximum_occupancy;

    wire output_transfer;

    assign output_transfer = m_valid && m_ready;

    fifo_performance_monitor #(
        .OCC_WIDTH(1),
        .COUNTER_WIDTH(COUNTER_WIDTH)
    ) output_performance_monitor (
        .clk(m_clk),
        .reset(!arst_n),

        // The Stage 6 asynchronous FIFO does not expose exact
        // occupancy. Do not invent an occupancy measurement.
        .occupancy(1'b0),

        // Input handshakes happen in independent clock domains.
        .write_request(1'b0),
        .write_accept(1'b0),

        // Count output requests and accepted output transfers.
        .read_request(m_valid),
        .read_accept(output_transfer),

        .active_cycles(output_active_cycles),
        .accepted_writes(unused_accepted_writes),
        .accepted_reads(output_accepted_beats),

        .write_stall_cycles(unused_write_stalls),
        .read_stall_cycles(output_stall_cycles),

        .rejected_writes(unused_rejected_writes),
        .rejected_reads(output_rejected_cycles),

        .maximum_occupancy(unused_maximum_occupancy)
    );

    // ---------------------------------------------------------
    // COMPLETED PACKET COUNTER
    //
    // A packet is counted only when its EOP beat is accepted.
    // A stalled EOP beat is not counted more than once.
    // ---------------------------------------------------------

    always @(posedge m_clk or negedge arst_n) begin
        if (!arst_n) begin
            completed_packets <= {COUNTER_WIDTH{1'b0}};
        end
        else begin
            if (output_transfer && m_last) begin
                completed_packets <= completed_packets + 1'b1;
            end
        end
    end

endmodule
