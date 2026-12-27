// ============================================================
// IntelliBuffer Stage 8 - Performance and Telemetry
//
// Input metrics are counted in each channel's s_clk domain.
// Output metrics are counted in the common m_clk domain.
//
// Throughput snapshots are beats per 1024 local clock cycles.
// Occupancy high-watermarks use the actual staging occupancy.
//
// This module observes the datapath. It does not control it.
// ============================================================

module intellibuffer_telemetry #(
    parameter PORTS = 4,
    parameter STAGE_OCC_WIDTH = 5,
    parameter COUNTER_WIDTH = 32,
    parameter INDEX_WIDTH = 2
)(
    input wire arst_n,

    // Independent input clock domains.
    input wire [PORTS-1:0] s_clk,
    input wire [PORTS-1:0] s_valid,
    input wire [PORTS-1:0] s_ready,

    // Actual staging FIFO status.
    input wire [PORTS*STAGE_OCC_WIDTH-1:0] stage_occupancy,
    input wire [PORTS-1:0] stage_overflow_pulse,
    input wire [PORTS-1:0] stage_underflow_pulse,

    // Common output clock domain.
    input wire m_clk,
    input wire m_valid,
    input wire m_ready,
    input wire m_last,
    input wire [INDEX_WIDTH-1:0] selected_channel,

    // Per-channel input metrics.
    output reg [PORTS*COUNTER_WIDTH-1:0] input_accepted_count,
    output reg [PORTS*COUNTER_WIDTH-1:0] input_stall_cycles,
    output reg [PORTS*COUNTER_WIDTH-1:0] input_overflow_count,
    output reg [PORTS*COUNTER_WIDTH-1:0] input_underflow_count,

    // Actual staging occupancy and high-watermark.
    output reg [PORTS*STAGE_OCC_WIDTH-1:0] occupancy_high_watermark,

    // Per-channel output metrics.
    output reg [PORTS*COUNTER_WIDTH-1:0] output_accepted_count,
    output reg [PORTS*COUNTER_WIDTH-1:0] output_stall_cycles,
    output reg [PORTS*COUNTER_WIDTH-1:0] completed_packet_count,

    // Throughput snapshots: accepted beats per 1024 local cycles.
    output reg [PORTS*COUNTER_WIDTH-1:0] input_throughput_1024,
    output reg [PORTS*COUNTER_WIDTH-1:0] output_throughput_1024,

    // Global output-domain metrics.
    output reg [COUNTER_WIDTH-1:0] output_active_cycles,
    output reg [COUNTER_WIDTH-1:0] output_total_stall_cycles,
    output reg [COUNTER_WIDTH-1:0] output_total_accepted_beats,
    output reg [COUNTER_WIDTH-1:0] output_total_packets
);

    genvar channel;

    // --------------------------------------------------------
    // Input-domain telemetry: one independent counter bank
    // per channel and its own input clock.
    // --------------------------------------------------------

    generate
        for (channel = 0; channel < PORTS; channel = channel + 1) begin : INPUT_METRICS

            reg [9:0] window_cycles;
            reg [COUNTER_WIDTH-1:0] window_beats;

            wire input_accept;
            wire [STAGE_OCC_WIDTH-1:0] current_occupancy;
            wire [STAGE_OCC_WIDTH-1:0] current_high_watermark;

            assign input_accept =
                s_valid[channel] && s_ready[channel];

            assign current_occupancy =
                stage_occupancy[
                    channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                ];

            assign current_high_watermark =
                occupancy_high_watermark[
                    channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                ];

            always @(posedge s_clk[channel] or negedge arst_n) begin
                if (!arst_n) begin
                    input_accepted_count[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <= {COUNTER_WIDTH{1'b0}};

                    input_stall_cycles[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <= {COUNTER_WIDTH{1'b0}};

                    input_overflow_count[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <= {COUNTER_WIDTH{1'b0}};

                    input_underflow_count[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <= {COUNTER_WIDTH{1'b0}};

                    occupancy_high_watermark[
                        channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                    ] <= {STAGE_OCC_WIDTH{1'b0}};

                    input_throughput_1024[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <= {COUNTER_WIDTH{1'b0}};

                    window_cycles <= 10'd0;
                    window_beats <= {COUNTER_WIDTH{1'b0}};
                end
                else begin
                    // Accepted input transfers.
                    if (input_accept) begin
                        input_accepted_count[
                            channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] <=
                            input_accepted_count[
                                channel*COUNTER_WIDTH +: COUNTER_WIDTH
                            ] + 1'b1;

                        window_beats <= window_beats + 1'b1;
                    end

                    // Backpressure is not a rejected operation.
                    if (s_valid[channel] && !s_ready[channel]) begin
                        input_stall_cycles[
                            channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] <=
                            input_stall_cycles[
                                channel*COUNTER_WIDTH +: COUNTER_WIDTH
                            ] + 1'b1;
                    end

                    // Count actual FIFO event pulses separately.
                    if (stage_overflow_pulse[channel]) begin
                        input_overflow_count[
                            channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] <=
                            input_overflow_count[
                                channel*COUNTER_WIDTH +: COUNTER_WIDTH
                            ] + 1'b1;
                    end

                    if (stage_underflow_pulse[channel]) begin
                        input_underflow_count[
                            channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] <=
                            input_underflow_count[
                                channel*COUNTER_WIDTH +: COUNTER_WIDTH
                            ] + 1'b1;
                    end

                    // Track the actual staging FIFO occupancy.
                    if (current_occupancy > current_high_watermark) begin
                        occupancy_high_watermark[
                            channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                        ] <= current_occupancy;
                    end

                    // Exactly 1024 cycles per measurement window.
                    if (window_cycles == 10'd1023) begin
                        input_throughput_1024[
                            channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] <= window_beats + input_accept;

                        window_cycles <= 10'd0;
                        window_beats <= {COUNTER_WIDTH{1'b0}};
                    end
                    else begin
                        window_cycles <= window_cycles + 1'b1;
                    end
                end
            end
        end
    endgenerate

    // --------------------------------------------------------
    // Output-domain telemetry.
    // Accepted output beats are attributed to the arbiter's
    // selected channel at the time of the handshake.
    // --------------------------------------------------------

 
    wire output_accept;
    wire selected_channel_valid;

    assign output_accept = m_valid && m_ready;
    assign selected_channel_valid = (selected_channel < PORTS);
    always @(posedge m_clk or negedge arst_n) begin
        if (!arst_n) begin
            output_accepted_count <= {PORTS*COUNTER_WIDTH{1'b0}};
            output_stall_cycles <= {PORTS*COUNTER_WIDTH{1'b0}};
            completed_packet_count <= {PORTS*COUNTER_WIDTH{1'b0}};
            output_active_cycles <= {COUNTER_WIDTH{1'b0}};
            output_total_stall_cycles <= {COUNTER_WIDTH{1'b0}};
            output_total_accepted_beats <= {COUNTER_WIDTH{1'b0}};
            output_total_packets <= {COUNTER_WIDTH{1'b0}};
        end
        else begin
            output_active_cycles <= output_active_cycles + 1'b1;

            // Count a real downstream stall separately from
            // an accepted output transfer.
            if (m_valid && !m_ready) begin
                output_total_stall_cycles <=
                    output_total_stall_cycles + 1'b1;

                if (selected_channel_valid) begin
                    output_stall_cycles[
                        selected_channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <=
                        output_stall_cycles[
                            selected_channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] + 1'b1;
                end
            end

            if (output_accept) begin
                output_total_accepted_beats <=
                    output_total_accepted_beats + 1'b1;
                if (selected_channel_valid) begin
                    output_accepted_count[
                        selected_channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <=
                        output_accepted_count[
                            selected_channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] + 1'b1;

                    if (m_last) begin
                        completed_packet_count[
                            selected_channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] <=
                            completed_packet_count[
                                selected_channel*COUNTER_WIDTH +: COUNTER_WIDTH
                            ] + 1'b1;
                    end
                end

                if (m_last) begin
                    output_total_packets <= output_total_packets + 1'b1;
                end
            end
        end
    end
    // --------------------------------------------------------
    // Per-channel output throughput windows.
    // All channels use m_clk, but each has an independent
    // accepted-beat counter.
    // --------------------------------------------------------

    generate
        for (channel = 0; channel < PORTS; channel = channel + 1) begin : OUTPUT_RATE_METRICS

            reg [9:0] rate_window_cycles;
            reg [COUNTER_WIDTH-1:0] rate_window_beats;

            wire channel_output_accept;

            assign channel_output_accept =
                output_accept &&
                selected_channel_valid &&
                (selected_channel == channel);

            always @(posedge m_clk or negedge arst_n) begin
                if (!arst_n) begin
                    rate_window_cycles <= 10'd0;
                    rate_window_beats <= {COUNTER_WIDTH{1'b0}};

                    output_throughput_1024[
                        channel*COUNTER_WIDTH +: COUNTER_WIDTH
                    ] <= {COUNTER_WIDTH{1'b0}};
                end
                else begin
                    if (channel_output_accept)
                        rate_window_beats <= rate_window_beats + 1'b1;

                    if (rate_window_cycles == 10'd1023) begin
                        output_throughput_1024[
                            channel*COUNTER_WIDTH +: COUNTER_WIDTH
                        ] <= rate_window_beats + channel_output_accept;

                        rate_window_cycles <= 10'd0;
                        rate_window_beats <= {COUNTER_WIDTH{1'b0}};
                    end
                    else begin
                        rate_window_cycles <= rate_window_cycles + 1'b1;
                    end
                end
            end
        end
    endgenerate
endmodule
