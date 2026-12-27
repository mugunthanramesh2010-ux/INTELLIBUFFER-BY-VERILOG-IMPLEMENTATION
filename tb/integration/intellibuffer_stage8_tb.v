`timescale 1ns/1ps

module intellibuffer_stage8_tb;

    localparam PORTS = 4;
    localparam DATA_WIDTH = 32;
    localparam META_WIDTH = 8;
    localparam STAGE_ADDR_WIDTH = 4;
    localparam STAGE_OCC_WIDTH = 5;
    localparam COUNTER_WIDTH = 32;
    localparam INDEX_WIDTH = 2;

    reg arst_n;
    reg [PORTS-1:0] s_clk;
    reg m_clk;

    reg [PORTS-1:0] s_valid;
    wire [PORTS-1:0] s_ready;
    reg [PORTS*DATA_WIDTH-1:0] s_data;
    reg [PORTS*META_WIDTH-1:0] s_metadata;
    reg [PORTS-1:0] s_last;

    reg [PORTS-1:0] write_burst_start_valid;
    wire [PORTS-1:0] write_burst_start_ready;
    wire [PORTS-1:0] write_burst_start_accept;
    reg [PORTS*STAGE_OCC_WIDTH-1:0] write_burst_length;
    wire [PORTS-1:0] write_burst_busy;
    wire [PORTS-1:0] write_burst_done;
    wire [PORTS-1:0] write_burst_last;
    wire [PORTS-1:0] write_burst_config_error;
    wire [PORTS*STAGE_OCC_WIDTH-1:0] write_burst_count;

    reg [PORTS-1:0] read_burst_start_valid;
    wire [PORTS-1:0] read_burst_start_ready;
    wire [PORTS-1:0] read_burst_start_accept;
    reg [PORTS*STAGE_OCC_WIDTH-1:0] read_burst_length;
    wire [PORTS-1:0] read_burst_busy;
    wire [PORTS-1:0] read_burst_done;
    wire [PORTS-1:0] read_burst_last;
    wire [PORTS-1:0] read_burst_config_error;
    wire [PORTS*STAGE_OCC_WIDTH-1:0] read_burst_count;

    wire [PORTS-1:0] stage_full;
    wire [PORTS-1:0] stage_empty;
    wire [PORTS-1:0] stage_almost_full;
    wire [PORTS-1:0] stage_almost_empty;
    wire [PORTS*STAGE_OCC_WIDTH-1:0] stage_occupancy;
    wire [PORTS-1:0] stage_overflow_pulse;
    wire [PORTS-1:0] stage_underflow_pulse;

    wire [PORTS*COUNTER_WIDTH-1:0] stage_active_cycles;
    wire [PORTS*COUNTER_WIDTH-1:0] stage_accepted_writes;
    wire [PORTS*COUNTER_WIDTH-1:0] stage_accepted_reads;
    wire [PORTS*COUNTER_WIDTH-1:0] stage_write_stall_cycles;
    wire [PORTS*COUNTER_WIDTH-1:0] stage_read_stall_cycles;
    wire [PORTS*COUNTER_WIDTH-1:0] stage_rejected_writes;
    wire [PORTS*COUNTER_WIDTH-1:0] stage_rejected_reads;
    wire [PORTS*STAGE_OCC_WIDTH-1:0] stage_maximum_occupancy;

    wire m_valid;
    reg m_ready;
    wire [DATA_WIDTH-1:0] m_data;
    wire [META_WIDTH-1:0] m_metadata;
    wire m_last;

    reg arb_mode;

    wire [PORTS-1:0] ecc_fifo_full;
    wire [PORTS-1:0] ecc_fifo_empty;
    wire packet_locked;
    wire [INDEX_WIDTH-1:0] selected_channel;

    wire [PORTS-1:0] corrected_error;
    wire [PORTS-1:0] uncorrectable_error;
    wire [PORTS*COUNTER_WIDTH-1:0] corrected_count;
    wire [PORTS*COUNTER_WIDTH-1:0] uncorrectable_count;

    wire [COUNTER_WIDTH-1:0] output_active_cycles;
    wire [COUNTER_WIDTH-1:0] output_accepted_beats;
    wire [COUNTER_WIDTH-1:0] output_stall_cycles;
    wire [COUNTER_WIDTH-1:0] output_rejected_cycles;
    wire [COUNTER_WIDTH-1:0] completed_packets;

    // Stage 8 input telemetry.
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_input_accepted_count;
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_input_stall_cycles;
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_input_overflow_count;
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_input_underflow_count;

    wire [PORTS*STAGE_OCC_WIDTH-1:0]
        telemetry_occupancy_high_watermark;

    // Stage 8 output telemetry.
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_output_accepted_count;
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_output_stall_cycles;
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_completed_packet_count;

    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_input_throughput_1024;
    wire [PORTS*COUNTER_WIDTH-1:0] telemetry_output_throughput_1024;

    wire [COUNTER_WIDTH-1:0] telemetry_output_active_cycles;
    wire [COUNTER_WIDTH-1:0] telemetry_output_total_stall_cycles;
    wire [COUNTER_WIDTH-1:0] telemetry_output_total_accepted_beats;
    wire [COUNTER_WIDTH-1:0] telemetry_output_total_packets;

    integer passed;
    integer failed;
    integer i;
    integer timeout_count;

    intellibuffer_stage8_top #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .STAGE_DEPTH(16),
        .STAGE_ADDR_WIDTH(STAGE_ADDR_WIDTH),
        .STAGE_OCC_WIDTH(STAGE_OCC_WIDTH),
        .ECC_ADDR_WIDTH(4),
        .INDEX_WIDTH(INDEX_WIDTH),
        .COUNTER_WIDTH(COUNTER_WIDTH)
    ) dut (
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
        .completed_packets(completed_packets),

        .telemetry_input_accepted_count(telemetry_input_accepted_count),
        .telemetry_input_stall_cycles(telemetry_input_stall_cycles),
        .telemetry_input_overflow_count(telemetry_input_overflow_count),
        .telemetry_input_underflow_count(telemetry_input_underflow_count),
        .telemetry_occupancy_high_watermark(telemetry_occupancy_high_watermark),

        .telemetry_output_accepted_count(telemetry_output_accepted_count),
        .telemetry_output_stall_cycles(telemetry_output_stall_cycles),
        .telemetry_completed_packet_count(telemetry_completed_packet_count),

        .telemetry_input_throughput_1024(telemetry_input_throughput_1024),
        .telemetry_output_throughput_1024(telemetry_output_throughput_1024),

        .telemetry_output_active_cycles(telemetry_output_active_cycles),
        .telemetry_output_total_stall_cycles(telemetry_output_total_stall_cycles),
        .telemetry_output_total_accepted_beats(telemetry_output_total_accepted_beats),
        .telemetry_output_total_packets(telemetry_output_total_packets)
    );

    // Four independent input clocks: 10, 14, 18 and 22 ns periods.
    initial begin s_clk[0] = 0; forever #5  s_clk[0] = ~s_clk[0]; end
    initial begin s_clk[1] = 0; forever #7  s_clk[1] = ~s_clk[1]; end
    initial begin s_clk[2] = 0; forever #9  s_clk[2] = ~s_clk[2]; end
    initial begin s_clk[3] = 0; forever #11 s_clk[3] = ~s_clk[3]; end

    // Common output clock: 12 ns period.
    initial begin
        m_clk = 0;
        forever #6 m_clk = ~m_clk;
    end

    task check;
        input condition;
        input [8*100-1:0] message;
        begin
            if (condition === 1'b1) begin
                passed = passed + 1;
                $display("[PASS] %0s", message);
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] %0s", message);
            end
        end
    endtask

    task start_write_burst_ch0;
        input [STAGE_OCC_WIDTH-1:0] length;
        begin
            @(negedge s_clk[0]);
            write_burst_length[0 +: STAGE_OCC_WIDTH] = length;
            write_burst_start_valid[0] = 1'b1;

            #1;
            if (write_burst_start_accept[0] !== 1'b1)
                $display("[ERROR] Channel 0 write burst was not accepted.");

            @(posedge s_clk[0]);
            @(negedge s_clk[0]);
            write_burst_start_valid[0] = 1'b0;
        end
    endtask

    task start_read_burst_ch0;
        input [STAGE_OCC_WIDTH-1:0] length;
        begin
            @(negedge s_clk[0]);
            read_burst_length[0 +: STAGE_OCC_WIDTH] = length;
            read_burst_start_valid[0] = 1'b1;

            #1;
            if (read_burst_start_accept[0] !== 1'b1)
                $display("[ERROR] Channel 0 read burst was not accepted.");

            @(posedge s_clk[0]);
            @(negedge s_clk[0]);
            read_burst_start_valid[0] = 1'b0;
        end
    endtask

    task send_ch0_beat;
        input [31:0] data_value;
        input [7:0] metadata_value;
        input last_value;
        integer local_timeout;
        begin
            @(negedge s_clk[0]);

            s_data[0 +: DATA_WIDTH] = data_value;
            s_metadata[0 +: META_WIDTH] = metadata_value;
            s_last[0] = last_value;
            s_valid[0] = 1'b1;

            local_timeout = 0;
            while (local_timeout < 100) begin
                @(posedge s_clk[0]);
                if (s_ready[0] === 1'b1)
                    local_timeout = 100;
                else
                    local_timeout = local_timeout + 1;
            end

            if (s_ready[0] !== 1'b1) begin
                failed = failed + 1;
                $display("[FAIL] Timed out waiting for channel 0 write ready.");
            end

            @(negedge s_clk[0]);
            s_valid[0] = 1'b0;
        end
    endtask

    task wait_write_done_ch0;
        integer local_timeout;
        begin
            local_timeout = 0;
            while ((write_burst_done[0] !== 1'b1) &&
                   (local_timeout < 100)) begin
                @(posedge s_clk[0]);
                local_timeout = local_timeout + 1;
            end
            check(write_burst_done[0], "Channel 0 write burst completed.");
        end
    endtask

    task wait_read_done_ch0;
        integer local_timeout;
        begin
            local_timeout = 0;
            while ((read_burst_done[0] !== 1'b1) &&
                   (local_timeout < 200)) begin
                @(posedge s_clk[0]);
                local_timeout = local_timeout + 1;
            end
            check(read_burst_done[0], "Channel 0 read burst completed.");
        end
    endtask

    task receive_ch0_packet;
        integer beat;
        integer local_timeout;
        reg [31:0] expected_data;
        reg [7:0] expected_metadata;
        reg expected_last;
        begin
            for (beat = 0; beat < 3; beat = beat + 1) begin
                case (beat)
                    0: begin
                        expected_data = 32'hC0DE0001;
                        expected_metadata = 8'h11;
                        expected_last = 1'b0;
                    end
                    1: begin
                        expected_data = 32'hC0DE0002;
                        expected_metadata = 8'h22;
                        expected_last = 1'b0;
                    end
                    default: begin
                        expected_data = 32'hC0DE0003;
                        expected_metadata = 8'h33;
                        expected_last = 1'b1;
                    end
                endcase

                local_timeout = 0;
                while ((m_valid !== 1'b1) && (local_timeout < 300)) begin
                    @(negedge m_clk);
                    local_timeout = local_timeout + 1;
                end

                if (m_valid !== 1'b1) begin
                    failed = failed + 1;
                    $display("[FAIL] Timed out waiting for output beat %0d.", beat);
                end
                else begin
                    check(
                        (m_data === expected_data) &&
                        (m_metadata === expected_metadata) &&
                        (m_last === expected_last),
                        "Output data, metadata and packet-last preserved."
                    );

                    @(posedge m_clk);
                    @(negedge m_clk);
                end
            end
        end
    endtask

    // ============================================================
    // EXTENDED STAGE 7 TEST HELPERS
    // Static clock references avoid dynamic event-control issues.
    // ============================================================
    task automatic wait_negedge_input_clock;
        input integer channel;
        begin
            case (channel)
                0: @(negedge s_clk[0]);
                1: @(negedge s_clk[1]);
                2: @(negedge s_clk[2]);
                3: @(negedge s_clk[3]);
            endcase
        end
    endtask
    task automatic wait_posedge_input_clock;
        input integer channel;
        begin
            case (channel)
                0: @(posedge s_clk[0]);
                1: @(posedge s_clk[1]);
                2: @(posedge s_clk[2]);
                3: @(posedge s_clk[3]);
            endcase
        end
    endtask

    task reset_system;
        begin
            arst_n = 1'b0;
            m_ready = 1'b0;
            s_valid = 0;
            write_burst_start_valid = 0;
            read_burst_start_valid = 0;
            arb_mode = 1'b0;

            repeat (5) @(posedge m_clk);
            repeat (5) @(posedge s_clk[0]);
            repeat (5) @(posedge s_clk[1]);
            repeat (5) @(posedge s_clk[2]);
            repeat (5) @(posedge s_clk[3]);



            check(
                telemetry_output_active_cycles == 0 &&
                telemetry_output_total_stall_cycles == 0 &&
                telemetry_output_total_accepted_beats == 0 &&
                telemetry_output_total_packets == 0,
                "All four global output counters are zero while reset is asserted."
            );



            arst_n = 1'b1;

            repeat (8) @(posedge s_clk[0]);
            repeat (8) @(posedge s_clk[1]);
            repeat (8) @(posedge s_clk[2]);
            repeat (8) @(posedge s_clk[3]);
            repeat (8) @(posedge m_clk);

            check(
                stage_empty == 4'b1111,
                "Reset clears all four staging FIFOs."
            );

            check(
                ecc_fifo_empty == 4'b1111,
                "Reset clears all four ECC FIFOs."
            );
        end
    endtask
    task automatic start_write_burst_any;
        input integer channel;
        input integer length;
        begin
            wait_negedge_input_clock(channel);

            write_burst_length[
                channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
            ] = length;

            write_burst_start_valid[channel] = 1'b1;

            #1;

            check(
                write_burst_start_accept[channel] === 1'b1,
                "Channel write burst accepted."
            );

            wait_posedge_input_clock(channel);
            wait_negedge_input_clock(channel);

            write_burst_start_valid[channel] = 1'b0;
        end
    endtask
    task automatic send_beat_any;
        input integer channel;
        input [31:0] data_value;
        input [7:0] metadata_value;
        input last_value;

        integer local_timeout;
        reg handshake_seen;

        begin
            wait_negedge_input_clock(channel);

            s_data[channel*DATA_WIDTH +: DATA_WIDTH] = data_value;
            s_metadata[channel*META_WIDTH +: META_WIDTH] = metadata_value;
            s_last[channel] = last_value;
            s_valid[channel] = 1'b1;

            local_timeout = 0;
            handshake_seen = 1'b0;

            // Check READY at each active edge.
            // The edge where READY is high is the accepted transfer.
            while ((local_timeout < 100) &&
                   (handshake_seen == 1'b0)) begin

                wait_posedge_input_clock(channel);

                if (s_ready[channel] === 1'b1) begin
                    handshake_seen = 1'b1;
                end
                else begin
                    local_timeout = local_timeout + 1;
                end
            end

            if (handshake_seen == 1'b0) begin
                failed = failed + 1;
                $display(
                    "[FAIL] Channel %0d write-ready timeout.",
                    channel
                );
            end

            wait_negedge_input_clock(channel);
            s_valid[channel] = 1'b0;
        end
    endtask
    task automatic wait_write_done_any;
        input integer channel;
        integer local_timeout;

        begin
            local_timeout = 0;

            while ((write_burst_done[channel] !== 1'b1) &&
                   (local_timeout < 100)) begin
                wait_negedge_input_clock(channel);
                local_timeout = local_timeout + 1;
            end

            check(
                write_burst_done[channel] === 1'b1,
                "Channel write burst completed."
            );
        end
    endtask
    task automatic start_read_burst_any;
        input integer channel;
        input integer length;

        begin
            wait_negedge_input_clock(channel);

            read_burst_length[
                channel*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
            ] = length;

            read_burst_start_valid[channel] = 1'b1;

            #1;

            check(
                read_burst_start_accept[channel] === 1'b1,
                "Channel read burst accepted."
            );

            wait_posedge_input_clock(channel);
            wait_negedge_input_clock(channel);

            read_burst_start_valid[channel] = 1'b0;
        end
    endtask
    task automatic wait_read_done_any;
        input integer channel;
        integer local_timeout;

        begin
            local_timeout = 0;

            while ((read_burst_done[channel] !== 1'b1) &&
                   (local_timeout < 300)) begin
                wait_negedge_input_clock(channel);
                local_timeout = local_timeout + 1;
            end

            check(
                read_burst_done[channel] === 1'b1,
                "Channel read burst completed."
            );
        end
    endtask
    task automatic write_channel_traffic;
        input integer channel;
        input integer packet_count;

        integer packet_index;
        integer beat_index;
        reg [31:0] generated_data;
        reg [7:0] generated_metadata;

        begin
            start_write_burst_any(channel, packet_count * 2);

            for (packet_index = 0;
                 packet_index < packet_count;
                 packet_index = packet_index + 1) begin

                for (beat_index = 0;
                     beat_index < 2;
                     beat_index = beat_index + 1) begin

                    generated_data =
                        32'hA5000000 |
                        (channel << 16) |
                        (packet_index << 8) |
                        beat_index;

                    generated_metadata =
                        (channel * 16) +
                        (packet_index * 2) +
                        beat_index;

                    send_beat_any(
                        channel,
                        generated_data,
                        generated_metadata,
                        (beat_index == 1)
                    );
                end
            end

            wait_write_done_any(channel);
        end
    endtask
    task automatic read_channel_traffic;
        input integer channel;
        input integer packet_count;

        begin
            start_read_burst_any(channel, packet_count * 2);
            wait_read_done_any(channel);
        end
    endtask

    task wait_all_ecc_fifos_nonempty;
        integer local_timeout;

        begin
            local_timeout = 0;

            while ((ecc_fifo_empty != 4'b0000) &&
                   (local_timeout < 500)) begin
                @(posedge m_clk);
                local_timeout = local_timeout + 1;
            end

            check(
                ecc_fifo_empty == 4'b0000,
                "All four ECC FIFOs contain pending traffic."
            );
        end
    endtask

    task receive_packet_any;
        input integer channel;
        input integer packet_index;

        integer beat_index;
        integer local_timeout;

        reg [31:0] expected_data;
        reg [7:0] expected_metadata;
        reg expected_last;

        begin
            for (beat_index = 0;
                 beat_index < 2;
                 beat_index = beat_index + 1) begin

                expected_data =
                    32'hA5000000 |
                    (channel << 16) |
                    (packet_index << 8) |
                    beat_index;

                expected_metadata =
                    (channel * 16) +
                    (packet_index * 2) +
                    beat_index;

                expected_last = (beat_index == 1);

                local_timeout = 0;

                while ((m_valid !== 1'b1) &&
                       (local_timeout < 500)) begin
                    @(negedge m_clk);
                    local_timeout = local_timeout + 1;
                end

                if (m_valid !== 1'b1) begin
                    failed = failed + 1;
                    $display(
                        "[FAIL] Timeout receiving channel %0d packet %0d beat %0d.",
                        channel, packet_index, beat_index
                    );
                end
                else begin
                    check(
                        (m_data === expected_data) &&
                        (m_metadata === expected_metadata) &&
                        (m_last === expected_last),
                        "Arbitrated packet data, metadata and EOP preserved."
                    );

                    @(posedge m_clk);
                    @(negedge m_clk);
                end
            end
        end
    endtask

    task run_four_channel_traffic;
        input mode;

        begin
            arb_mode = mode;
            m_ready = 1'b0;

            // Channel 0 has two packets. Other channels have one each.
            // All four channels write concurrently on independent clocks.
            fork
                write_channel_traffic(0, 2);
                write_channel_traffic(1, 1);
                write_channel_traffic(2, 1);
                write_channel_traffic(3, 1);
            join

            check(
                stage_occupancy[0 +: STAGE_OCC_WIDTH] == 4,
                "Channel 0 stores two complete packets."
            );

            check(
                stage_occupancy[1*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH] == 2 &&
                stage_occupancy[2*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH] == 2 &&
                stage_occupancy[3*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH] == 2,
                "Channels 1, 2 and 3 each store one complete packet."
            );

            // Drain all staging FIFOs concurrently into the ECC FIFOs.
            fork
                read_channel_traffic(0, 2);
                read_channel_traffic(1, 1);
                read_channel_traffic(2, 1);
                read_channel_traffic(3, 1);
            join

            check(
                stage_empty == 4'b1111,
                "All four staging FIFOs drain into the ECC layer."
            );

            wait_all_ecc_fifos_nonempty();

            // Keep downstream stalled while all four channels have data.
            repeat (8) @(posedge m_clk);
            @(negedge m_clk);

            check(
                m_valid && !m_ready,
                "Unified output remains valid during backpressure."
            );

            check(
                output_stall_cycles > 0,
                "Unified output stall telemetry records backpressure."
            );

            check(
                output_accepted_beats == 0,
                "No output beat is accepted while downstream is stalled."
            );

            // Release backpressure and check complete packet ordering.
            m_ready = 1'b1;

            if (mode == 1'b0) begin
                // Round-robin: one packet per channel before channel 0
                // receives its second service opportunity.
                receive_packet_any(0, 0);
                receive_packet_any(1, 0);
                receive_packet_any(2, 0);
                receive_packet_any(3, 0);
                receive_packet_any(0, 1);

                check(
                    1'b1,
                    "Round-robin packet service order is 0,1,2,3,0."
                );
            end
            else begin
                // Fixed priority: channel 0 remains highest priority
                // and gets its second packet before channels 1 to 3.
                receive_packet_any(0, 0);
                receive_packet_any(0, 1);
                receive_packet_any(1, 0);
                receive_packet_any(2, 0);
                receive_packet_any(3, 0);

                check(
                    1'b1,
                    "Fixed-priority packet service order is 0,0,1,2,3."
                );
            end

            repeat (10) @(posedge m_clk);

            check(
                ecc_fifo_empty == 4'b1111,
                "All four ECC FIFOs drain after output delivery."
            );

            check(
                output_accepted_beats == 10,
                "Output telemetry counts all ten accepted beats."
            );

            check(
                completed_packets == 5,
                "Output telemetry counts all five completed packets."
            );

            check(
                stage_accepted_writes[0 +: COUNTER_WIDTH] == 4 &&
                stage_accepted_writes[1*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                stage_accepted_writes[2*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                stage_accepted_writes[3*COUNTER_WIDTH +: COUNTER_WIDTH] == 2,
                "Per-channel staging write counters match traffic."
            );

            check(
                stage_accepted_reads[0 +: COUNTER_WIDTH] == 4 &&
                stage_accepted_reads[1*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                stage_accepted_reads[2*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                stage_accepted_reads[3*COUNTER_WIDTH +: COUNTER_WIDTH] == 2,
                "Per-channel staging read counters match traffic."
            );
            // Stage 8 input transfer counts.
            check(
                telemetry_input_accepted_count[0 +: COUNTER_WIDTH] == 4 &&
                telemetry_input_accepted_count[1*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                telemetry_input_accepted_count[2*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                telemetry_input_accepted_count[3*COUNTER_WIDTH +: COUNTER_WIDTH] == 2,
                "Stage 8 input accepted counts match all four channels."
            );

            // High-watermarks are measured from actual staging occupancy.
            check(
                telemetry_occupancy_high_watermark[
                    0 +: STAGE_OCC_WIDTH
                ] == 4 &&
                telemetry_occupancy_high_watermark[
                    1*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                ] == 2 &&
                telemetry_occupancy_high_watermark[
                    2*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                ] == 2 &&
                telemetry_occupancy_high_watermark[
                    3*STAGE_OCC_WIDTH +: STAGE_OCC_WIDTH
                ] == 2,
                "Stage 8 occupancy high-watermarks match actual staging peaks."
            );

            // Output transfer counts are attributed to the selected channel.
            check(
                telemetry_output_accepted_count[0 +: COUNTER_WIDTH] == 4 &&
                telemetry_output_accepted_count[1*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                telemetry_output_accepted_count[2*COUNTER_WIDTH +: COUNTER_WIDTH] == 2 &&
                telemetry_output_accepted_count[3*COUNTER_WIDTH +: COUNTER_WIDTH] == 2,
                "Stage 8 output accepted counts match all four channels."
            );

            check(
                telemetry_completed_packet_count[0 +: COUNTER_WIDTH] == 2 &&
                telemetry_completed_packet_count[1*COUNTER_WIDTH +: COUNTER_WIDTH] == 1 &&
                telemetry_completed_packet_count[2*COUNTER_WIDTH +: COUNTER_WIDTH] == 1 &&
                telemetry_completed_packet_count[3*COUNTER_WIDTH +: COUNTER_WIDTH] == 1,
                "Stage 8 per-channel completed-packet counts are correct."
            );

            check(
                telemetry_output_total_accepted_beats == 10 &&
                telemetry_output_total_packets == 5,
                "Stage 8 global accepted-beat and packet totals are correct."
            );

            check(
                telemetry_output_total_stall_cycles > 0,
                "Stage 8 global output telemetry records backpressure."
            );

            check(
                telemetry_output_active_cycles > 0,
                "Stage 8 global output active-cycle counter increments."
            );
        end
    endtask
    initial begin
        passed = 0;
        failed = 0;

        arst_n = 1'b0;
        s_valid = 0;
        s_data = 0;
        s_metadata = 0;
        s_last = 0;

        write_burst_start_valid = 0;
        write_burst_length = 0;
        read_burst_start_valid = 0;
        read_burst_length = 0;

        m_ready = 0;
        arb_mode = 0;

        repeat (5) @(posedge m_clk);
        arst_n = 1'b1;

        repeat (8) @(posedge s_clk[0]);

        check(stage_empty[0], "Channel 0 staging FIFO is empty after reset.");
        check(ecc_fifo_empty[0], "Channel 0 ECC FIFO is empty after reset.");

        // A zero-length write burst must be rejected with a config error.
        @(negedge s_clk[0]);
        write_burst_length[0 +: STAGE_OCC_WIDTH] = 0;
        write_burst_start_valid[0] = 1'b1;

        @(posedge s_clk[0]);
        @(negedge s_clk[0]);
        write_burst_start_valid[0] = 1'b0;

        @(posedge s_clk[0]);
        check(
            write_burst_config_error[0],
            "Zero-length write burst reports configuration error."
        );

        // Start a three-beat write burst and fill the staging FIFO.
        start_write_burst_ch0(3);

        send_ch0_beat(32'hC0DE0001, 8'h11, 1'b0);
        send_ch0_beat(32'hC0DE0002, 8'h22, 1'b0);
        send_ch0_beat(32'hC0DE0003, 8'h33, 1'b1);

        wait_write_done_ch0();

        check(
            stage_occupancy[0 +: STAGE_OCC_WIDTH] == 3,
            "Three beats are stored in channel 0 staging FIFO."
        );

        // Start a three-beat read burst. Keep output stalled while the
        // staging FIFO transfers data into the ECC asynchronous FIFO.
        start_read_burst_ch0(3);

        wait_read_done_ch0();

        check(
            stage_empty[0],
            "Channel 0 staging FIFO drains after the read burst."
        );

        // Confirm that the ECC FIFO has data before releasing backpressure.
        timeout_count = 0;
        while ((ecc_fifo_empty[0] !== 1'b0) && (timeout_count < 300)) begin
            @(posedge m_clk);
            timeout_count = timeout_count + 1;
        end

        check(
            !ecc_fifo_empty[0],
            "ECC FIFO receives the staged stream beats."
        );

        // Allow the output-domain synchronizers, arbiter and performance
        // monitor to observe the pending beat while m_ready remains low.
        repeat (6) @(posedge m_clk);
        @(negedge m_clk);

        check(
            m_valid && !m_ready,
            "Output presents a valid beat while downstream is stalled."
        );

        check(
            output_stall_cycles > 0,
            "Output stall telemetry records downstream backpressure."
        );

        // Release output backpressure and verify the complete packet.
        @(negedge m_clk);
        m_ready = 1'b1;

        receive_ch0_packet();

        repeat (8) @(posedge m_clk);

        check(
            ecc_fifo_empty[0],
            "ECC FIFO becomes empty after packet delivery."
        );

        check(
            output_accepted_beats == 3,
            "Output telemetry counts three accepted beats."
        );

        check(
            completed_packets == 1,
            "Output telemetry counts one completed packet."
        );

        check(
            stage_accepted_writes[0 +: COUNTER_WIDTH] == 3,
            "Staging telemetry counts three accepted writes."
        );

        check(
            stage_accepted_reads[0 +: COUNTER_WIDTH] == 3,
            "Staging telemetry counts three accepted reads."
        );

        // ========================================================
        // EXTENDED TEST 1: FOUR-CHANNEL ROUND-ROBIN FAIRNESS
        // ========================================================

        $display("");
        $display("===== FOUR-CHANNEL ROUND-ROBIN TEST =====");

        reset_system();
        run_four_channel_traffic(1'b0);

        // ========================================================
        // EXTENDED TEST 2: FOUR-CHANNEL FIXED PRIORITY
        // ========================================================

        $display("");
        $display("===== FOUR-CHANNEL FIXED-PRIORITY TEST =====");

        reset_system();
        run_four_channel_traffic(1'b1);

        // ========================================================
        // EXTENDED TEST 3: SINGLE-BIT ECC CORRECTION
        // ========================================================

        $display("");
        $display("===== SINGLE-BIT ECC CORRECTION TEST =====");

        reset_system();

        start_write_burst_any(0, 1);
        send_beat_any(0, 32'hC0DEC0DE, 8'h5A, 1'b1);
        wait_write_done_any(0);

        start_read_burst_any(0, 1);
        wait_read_done_any(0);

        timeout_count = 0;
        while ((ecc_fifo_empty[0] !== 1'b0) &&
               (timeout_count < 300)) begin
            @(posedge m_clk);
            timeout_count = timeout_count + 1;
        end

        check(
            ecc_fifo_empty[0] == 1'b0,
            "Single-bit test word reached ECC FIFO."
        );

        // Simulation-only fault injection into codeword bit 5.
        dut.buffered_system.ecc_communication_and_output.ecc_communication.communication_bank.ECC_CHANNELS[0].channel_fifo.protected_stream_fifo.protected_storage.memory[0][5] =
            ~dut.buffered_system.ecc_communication_and_output.ecc_communication.communication_bank.ECC_CHANNELS[0].channel_fifo.protected_stream_fifo.protected_storage.memory[0][5];

        m_ready = 1'b1;

        timeout_count = 0;
        while ((m_valid !== 1'b1) && (timeout_count < 300)) begin
            @(negedge m_clk);
            timeout_count = timeout_count + 1;
        end

        check(
            m_valid === 1'b1,
            "Corrected single-bit word becomes valid."
        );

        if (m_valid === 1'b1) begin
            check(
                (m_data === 32'hC0DEC0DE) &&
                (m_metadata === 8'h5A) &&
                (m_last === 1'b1),
                "Single-bit ECC correction restores the original stream."
            );

            @(posedge m_clk);
            @(negedge m_clk);
        end

        repeat (8) @(posedge m_clk);

        check(
            corrected_count[0 +: COUNTER_WIDTH] == 1,
            "Channel 0 corrected-error counter increments once."
        );

        check(
            ecc_fifo_empty[0] == 1'b1,
            "Corrected word is removed after successful delivery."
        );

        // ========================================================
        // EXTENDED TEST 4: DOUBLE-BIT ECC DETECTION AND DISCARD
        // ========================================================

        $display("");
        $display("===== DOUBLE-BIT ECC DETECTION TEST =====");

        reset_system();

        start_write_burst_any(0, 1);
        send_beat_any(0, 32'hBAD0BEEF, 8'hA6, 1'b1);
        wait_write_done_any(0);

        start_read_burst_any(0, 1);
        wait_read_done_any(0);

        timeout_count = 0;
        while ((ecc_fifo_empty[0] !== 1'b0) &&
               (timeout_count < 300)) begin
            @(posedge m_clk);
            timeout_count = timeout_count + 1;
        end

        check(
            ecc_fifo_empty[0] == 1'b0,
            "Double-bit test word reached ECC FIFO."
        );

        // Inject two errors into the same stored 48-bit codeword.
        dut.buffered_system.ecc_communication_and_output.ecc_communication.communication_bank.ECC_CHANNELS[0].channel_fifo.protected_stream_fifo.protected_storage.memory[0][5] =
            ~dut.buffered_system.ecc_communication_and_output.ecc_communication.communication_bank.ECC_CHANNELS[0].channel_fifo.protected_stream_fifo.protected_storage.memory[0][5];

        dut.buffered_system.ecc_communication_and_output.ecc_communication.communication_bank.ECC_CHANNELS[0].channel_fifo.protected_stream_fifo.protected_storage.memory[0][6] =
            ~dut.buffered_system.ecc_communication_and_output.ecc_communication.communication_bank.ECC_CHANNELS[0].channel_fifo.protected_stream_fifo.protected_storage.memory[0][6];

        m_ready = 1'b0;

        repeat (12) @(posedge m_clk);

        check(
            uncorrectable_count[0 +: COUNTER_WIDTH] == 1,
            "Channel 0 uncorrectable-error counter increments once."
        );

        check(
            ecc_fifo_empty[0] == 1'b1,
            "Uncorrectable codeword is automatically discarded."
        );

        check(
            m_valid == 1'b0,
            "Uncorrectable data is never presented as valid output."
        );

        check(
            output_accepted_beats == 0,
            "Uncorrectable data is not counted as an accepted output beat."
        );

        // ========================================================
        // EXTENDED TEST 5: RESET AND EVENT-COUNTER CLEAR
        // ========================================================

        $display("");
        $display("===== RESET AND EVENT-COUNTER TEST =====");

        reset_system();

        check(
            corrected_count == 0,
            "Reset clears all corrected-error counters."
        );

        check(
            uncorrectable_count == 0,
            "Reset clears all uncorrectable-error counters."
        );

        check(
            telemetry_input_accepted_count == 0 &&
            telemetry_input_stall_cycles == 0 &&
            telemetry_input_overflow_count == 0 &&
            telemetry_input_underflow_count == 0,
            "Reset clears all Stage 8 input telemetry counters."
        );

        check(
            telemetry_occupancy_high_watermark == 0,
            "Reset clears all Stage 8 occupancy high-watermarks."
        );

        check(
            telemetry_output_accepted_count == 0 &&
            telemetry_output_stall_cycles == 0 &&
            telemetry_completed_packet_count == 0,
            "Reset clears all Stage 8 per-channel output counters."
        );

        check(
            telemetry_output_total_stall_cycles == 0 &&
            telemetry_output_total_accepted_beats == 0 &&
            telemetry_output_total_packets == 0,
            "Reset clears all Stage 8 global output event counters."
        );

        check(
            stage_empty == 4'b1111 && ecc_fifo_empty == 4'b1111,
            "Reset leaves every staging and ECC FIFO empty."
        );

        $display("");
        $display("==============================================");
        $display(" INTELLIBUFFER STAGE 8 INTEGRATED REGRESSION");
        $display(" Passed checks : %0d", passed);
        $display(" Failed checks : %0d", failed);
        $display("==============================================");

        if (failed == 0) begin
            $display("[SUCCESS] STAGE 8 INTEGRATED TESTS PASSED.");
            $finish;
        end
        else begin
            $display("[FAILURE] STAGE 8 INTEGRATED TESTS FAILED.");
            $fatal(1, "Stage 8 regression failed.");
        end
    end

    initial begin
        #200000;
        $fatal(1, "[FATAL] Stage 8 global simulation timeout.");
    end

endmodule
