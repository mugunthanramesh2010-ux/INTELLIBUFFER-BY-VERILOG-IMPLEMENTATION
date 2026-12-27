`timescale 1ns/1ps

module intellibuffer_unified_tb;

    localparam PORTS = 4;
    localparam DATA_WIDTH = 32;
    localparam META_WIDTH = 8;
    localparam ADDR_WIDTH = 4;
    localparam INDEX_WIDTH = 2;
    localparam COUNTER_WIDTH = 32;
    localparam DEPTH = (1 << ADDR_WIDTH);

    reg arst_n;

    reg [PORTS-1:0] s_clk;
    reg [PORTS-1:0] s_valid;
    wire [PORTS-1:0] s_ready;
    reg [PORTS*DATA_WIDTH-1:0] s_data;
    reg [PORTS*META_WIDTH-1:0] s_metadata;
    reg [PORTS-1:0] s_last;

    reg m_clk;
    wire m_valid;
    reg m_ready;
    wire [DATA_WIDTH-1:0] m_data;
    wire [META_WIDTH-1:0] m_metadata;
    wire m_last;

    reg arb_mode;

    wire [PORTS-1:0] fifo_full;
    wire [PORTS-1:0] fifo_empty;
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

    integer passed;
    integer failed;
    integer timeout_count;
    integer i;

    reg [DATA_WIDTH-1:0] held_data;
    reg [META_WIDTH-1:0] held_metadata;
    reg held_last;

    // --------------------------------------------------------
    // DUT
    // --------------------------------------------------------

    intellibuffer_unified_top #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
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
        .uncorrectable_count(uncorrectable_count),

        .output_active_cycles(output_active_cycles),
        .output_accepted_beats(output_accepted_beats),
        .output_stall_cycles(output_stall_cycles),
        .output_rejected_cycles(output_rejected_cycles),

        .completed_packets(completed_packets)
    );

    // --------------------------------------------------------
    // INDEPENDENT INPUT CLOCKS
    // Periods: 10 ns, 14 ns, 18 ns, 22 ns.
    // --------------------------------------------------------

    initial begin
        s_clk[0] = 1'b0;
        forever #5 s_clk[0] = ~s_clk[0];
    end

    initial begin
        s_clk[1] = 1'b0;
        forever #7 s_clk[1] = ~s_clk[1];
    end

    initial begin
        s_clk[2] = 1'b0;
        forever #9 s_clk[2] = ~s_clk[2];
    end

    initial begin
        s_clk[3] = 1'b0;
        forever #11 s_clk[3] = ~s_clk[3];
    end

    // Common output clock: 12 ns period.
    initial begin
        m_clk = 1'b0;
        forever #6 m_clk = ~m_clk;
    end

    // --------------------------------------------------------
    // CHECK HELPER
    // --------------------------------------------------------

    task check;
        input condition;
        input [8*120-1:0] message;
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

    // --------------------------------------------------------
    // RESET
    // Wait for the slowest input clock's reset synchronizer.
    // --------------------------------------------------------

    task reset_dut;
        begin
            arst_n = 1'b0;

            s_valid = {PORTS{1'b0}};
            s_data = {(PORTS*DATA_WIDTH){1'b0}};
            s_metadata = {(PORTS*META_WIDTH){1'b0}};
            s_last = {PORTS{1'b0}};

            m_ready = 1'b0;
            arb_mode = 1'b0;

            repeat (5) @(posedge s_clk[3]);
            repeat (3) @(posedge m_clk);

            @(negedge m_clk);
            arst_n = 1'b1;

            repeat (5) @(posedge s_clk[3]);
            repeat (3) @(posedge m_clk);

            @(negedge m_clk);
        end
    endtask

    // --------------------------------------------------------
    // SEND ONE WORD TO A SELECTED INPUT CHANNEL
    // A write is accepted only on s_valid && s_ready.
    // --------------------------------------------------------

    task send_word;
        input integer channel;
        input [DATA_WIDTH-1:0] data_value;
        input [META_WIDTH-1:0] metadata_value;
        input last_value;

        integer local_timeout;

        begin
            local_timeout = 0;

            @(negedge s_clk[channel]);

            s_data[channel*DATA_WIDTH +: DATA_WIDTH] = data_value;
            s_metadata[channel*META_WIDTH +: META_WIDTH] =
                metadata_value;
            s_last[channel] = last_value;
            s_valid[channel] = 1'b1;

            while ((s_ready[channel] !== 1'b1) &&
                   (local_timeout < 100)) begin
                @(negedge s_clk[channel]);
                local_timeout = local_timeout + 1;
            end

            if (s_ready[channel] !== 1'b1) begin
                failed = failed + 1;
                $display(
                    "[FAIL] Input channel %0d did not become ready",
                    channel
                );
                s_valid[channel] = 1'b0;
            end
            else begin
                @(posedge s_clk[channel]);
                #1;

                @(negedge s_clk[channel]);
                s_valid[channel] = 1'b0;
            end
        end
    endtask

    // --------------------------------------------------------
    // WAIT FOR OUTPUT VALID
    // --------------------------------------------------------

    task wait_for_output;
        integer local_timeout;
        begin
            local_timeout = 0;

            while ((m_valid !== 1'b1) &&
                   (local_timeout < 200)) begin
                @(negedge m_clk);
                local_timeout = local_timeout + 1;
            end

            if (m_valid !== 1'b1) begin
                failed = failed + 1;
                $display("[FAIL] Timed out waiting for output valid");
            end
        end
    endtask

    // --------------------------------------------------------
    // CHECK AND ACCEPT ONE OUTPUT WORD
    // Caller must set m_ready = 1.
    // --------------------------------------------------------

    task expect_output;
        input [DATA_WIDTH-1:0] expected_data;
        input [META_WIDTH-1:0] expected_metadata;
        input expected_last;
        input [8*120-1:0] message;

        begin
            wait_for_output;

            if (m_valid === 1'b1) begin
                check(
                    m_data === expected_data &&
                    m_metadata === expected_metadata &&
                    m_last === expected_last,
                    message
                );

                @(posedge m_clk);
                #1;
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 1: ROUND-ROBIN ARBITRATION
    // Four one-beat packets should be served 0,1,2,3.
    // --------------------------------------------------------

    task test_round_robin;
        begin
            $display("");
            $display("================================================");
            $display("TEST 1: ROUND-ROBIN FOUR-CHANNEL ARBITRATION");
            $display("================================================");

            reset_dut;

            arb_mode = 1'b0;
            m_ready = 1'b0;

            send_word(0, 32'hA0000000, 8'h10, 1'b1);
            send_word(1, 32'hA1000001, 8'h11, 1'b1);
            send_word(2, 32'hA2000002, 8'h12, 1'b1);
            send_word(3, 32'hA3000003, 8'h13, 1'b1);

            m_ready = 1'b1;

            expect_output(
                32'hA0000000, 8'h10, 1'b1,
                "Round-robin first selects channel 0"
            );

            expect_output(
                32'hA1000001, 8'h11, 1'b1,
                "Round-robin next selects channel 1"
            );

            expect_output(
                32'hA2000002, 8'h12, 1'b1,
                "Round-robin next selects channel 2"
            );

            expect_output(
                32'hA3000003, 8'h13, 1'b1,
                "Round-robin next selects channel 3"
            );

            check(
                completed_packets == 4,
                "Four accepted EOP beats count as four packets"
            );
        end
    endtask

    // --------------------------------------------------------
    // TEST 2: FIXED-PRIORITY ARBITRATION
    // Channel 0 has two packets and must be served first.
    // --------------------------------------------------------

    task test_fixed_priority;
        begin
            $display("");
            $display("================================================");
            $display("TEST 2: FIXED-PRIORITY ARBITRATION");
            $display("================================================");

            reset_dut;

            arb_mode = 1'b1;
            m_ready = 1'b0;

            send_word(0, 32'hB0000000, 8'h20, 1'b1);
            send_word(0, 32'hB0000001, 8'h21, 1'b1);
            send_word(1, 32'hB1000000, 8'h30, 1'b1);
            send_word(2, 32'hB2000000, 8'h40, 1'b1);
            send_word(3, 32'hB3000000, 8'h50, 1'b1);

            m_ready = 1'b1;

            expect_output(
                32'hB0000000, 8'h20, 1'b1,
                "Fixed priority serves channel 0 first"
            );

            expect_output(
                32'hB0000001, 8'h21, 1'b1,
                "Fixed priority continues serving channel 0"
            );

            expect_output(
                32'hB1000000, 8'h30, 1'b1,
                "Fixed priority selects channel 1 after channel 0 drains"
            );

            expect_output(
                32'hB2000000, 8'h40, 1'b1,
                "Fixed priority selects channel 2 next"
            );

            expect_output(
                32'hB3000000, 8'h50, 1'b1,
                "Fixed priority selects channel 3 last"
            );

            check(
                completed_packets == 5,
                "Fixed-priority phase counts five completed packets"
            );
        end
    endtask

    // --------------------------------------------------------
    // TEST 3: PACKET BOUNDARIES AND PACKET LOCK
    // Channel 0 must finish its packet before channel 1 begins.
    // --------------------------------------------------------

    task test_packet_lock;
        begin
            $display("");
            $display("================================================");
            $display("TEST 3: PACKET LOCK AND PACKET BOUNDARIES");
            $display("================================================");

            reset_dut;

            arb_mode = 1'b0;
            m_ready = 1'b0;

            // Channel 0 packet: two beats.
            send_word(0, 32'hC0000000, 8'h61, 1'b0);
            send_word(0, 32'hC0000001, 8'h62, 1'b1);

            // Channel 1 packet: two beats.
            send_word(1, 32'hC1000000, 8'h71, 1'b0);
            send_word(1, 32'hC1000001, 8'h72, 1'b1);

            m_ready = 1'b1;

            expect_output(
                32'hC0000000, 8'h61, 1'b0,
                "Channel 0 packet begins with non-EOP beat"
            );

            check(
                packet_locked === 1'b1,
                "Accepted non-EOP beat acquires packet lock"
            );

            expect_output(
                32'hC0000001, 8'h62, 1'b1,
                "Channel 0 packet EOP is delivered before channel 1"
            );

            check(
                packet_locked === 1'b0,
                "Accepted EOP releases packet lock"
            );

            expect_output(
                32'hC1000000, 8'h71, 1'b0,
                "Channel 1 packet starts after channel 0 EOP"
            );

            expect_output(
                32'hC1000001, 8'h72, 1'b1,
                "Channel 1 packet EOP is delivered"
            );

            check(
                completed_packets == 2,
                "Two multi-beat packets produce two completions"
            );
        end
    endtask

    // --------------------------------------------------------
    // TEST 4: OUTPUT BACKPRESSURE AND PERFORMANCE COUNTERS
    // --------------------------------------------------------

    task test_backpressure;
        begin
            $display("");
            $display("================================================");
            $display("TEST 4: OUTPUT BACKPRESSURE AND TELEMETRY");
            $display("================================================");

            reset_dut;

            arb_mode = 1'b0;
            m_ready = 1'b0;

            send_word(2, 32'hD00DFEED, 8'h77, 1'b1);

            wait_for_output;

            held_data = m_data;
            held_metadata = m_metadata;
            held_last = m_last;

            repeat (4) begin
                @(posedge m_clk);
                #1;

                if (
                    m_valid !== 1'b1 ||
                    m_data !== held_data ||
                    m_metadata !== held_metadata ||
                    m_last !== held_last
                ) begin
                    failed = failed + 1;
                    $display(
                        "[FAIL] Output changed during downstream backpressure"
                    );
                end
            end

            check(
                output_stall_cycles >= 4,
                "Output performance monitor records stalled cycles"
            );

            check(
                output_rejected_cycles == output_stall_cycles,
                "Existing rejected-read counter matches stall counter"
            );

            check(
                completed_packets == 0,
                "Stalled EOP does not count as a completed packet"
            );

            m_ready = 1'b1;

            expect_output(
                32'hD00DFEED, 8'h77, 1'b1,
                "Stalled output transfers correctly when ready returns"
            );

            check(
                output_accepted_beats == 1,
                "Output performance monitor counts one accepted beat"
            );

            check(
                completed_packets == 1,
                "Accepted EOP increments completed packet counter once"
            );
        end
    endtask

    // --------------------------------------------------------
    // TEST 5: SINGLE-BIT ECC CORRECTION
    // Inject one bit error into channel 0, FIFO address 0.
    // --------------------------------------------------------

    task test_single_bit_correction;
        begin
            $display("");
            $display("================================================");
            $display("TEST 5: SINGLE-BIT ECC CORRECTION");
            $display("================================================");

            reset_dut;

            arb_mode = 1'b0;
            m_ready = 1'b0;

            send_word(0, 32'hECCE0001, 8'h81, 1'b1);

            // Simulation-only fault injection:
            // Flip bit 5 in the first stored 48-bit codeword.
            dut.ecc_communication.communication_bank.
                ECC_CHANNELS[0].channel_fifo.
                protected_stream_fifo.protected_storage.memory[0][5]
                = ~dut.ecc_communication.communication_bank.
                ECC_CHANNELS[0].channel_fifo.
                protected_stream_fifo.protected_storage.memory[0][5];

            m_ready = 1'b1;

            timeout_count = 0;

            while ((corrected_error[0] !== 1'b1) &&
                   (timeout_count < 200)) begin
                @(negedge m_clk);
                timeout_count = timeout_count + 1;
            end

            if (corrected_error[0] === 1'b1) begin
                check(
                    m_valid === 1'b1 &&
                    m_data === 32'hECCE0001 &&
                    m_metadata === 8'h81 &&
                    m_last === 1'b1,
                    "Single-bit error is corrected before output"
                );

                @(posedge m_clk);
                #1;

                check(
                    corrected_count[0 +: COUNTER_WIDTH] == 1,
                    "Channel 0 corrected-error counter increments once"
                );

                check(
                    completed_packets == 1,
                    "Corrected EOP is counted after successful acceptance"
                );
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Single-bit correction event timed out");
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 6: DOUBLE-BIT ECC DETECTION AND DISCARD
    // --------------------------------------------------------

    task test_double_bit_detection;
        begin
            $display("");
            $display("================================================");
            $display("TEST 6: DOUBLE-BIT ECC DETECTION AND DISCARD");
            $display("================================================");

            reset_dut;

            arb_mode = 1'b0;
            m_ready = 1'b1;

            send_word(0, 32'hBAD00002, 8'h91, 1'b1);

            // Inject two errors into the same stored codeword.
            dut.ecc_communication.communication_bank.
                ECC_CHANNELS[0].channel_fifo.
                protected_stream_fifo.protected_storage.memory[0][5]
                = ~dut.ecc_communication.communication_bank.
                ECC_CHANNELS[0].channel_fifo.
                protected_stream_fifo.protected_storage.memory[0][5];

            dut.ecc_communication.communication_bank.
                ECC_CHANNELS[0].channel_fifo.
                protected_stream_fifo.protected_storage.memory[0][6]
                = ~dut.ecc_communication.communication_bank.
                ECC_CHANNELS[0].channel_fifo.
                protected_stream_fifo.protected_storage.memory[0][6];

            timeout_count = 0;

            while ((uncorrectable_error[0] !== 1'b1) &&
                   (timeout_count < 200)) begin
                @(negedge m_clk);
                timeout_count = timeout_count + 1;
            end

            if (uncorrectable_error[0] === 1'b1) begin
                check(
                    m_valid === 1'b0,
                    "Uncorrectable word is not exposed as valid output"
                );

                @(posedge m_clk);
                #1;

                timeout_count = 0;

                while ((fifo_empty[0] !== 1'b1) &&
                       (timeout_count < 100)) begin
                    @(negedge m_clk);
                    timeout_count = timeout_count + 1;
                end

                check(
                    fifo_empty[0] === 1'b1,
                    "Uncorrectable word is automatically discarded"
                );

                check(
                    uncorrectable_count[0 +: COUNTER_WIDTH] == 1,
                    "Channel 0 uncorrectable counter increments once"
                );

                check(
                    completed_packets == 0,
                    "Discarded corrupt EOP is not counted as completed"
                );
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Uncorrectable ECC event timed out");
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 7: RESET BEHAVIOUR
    // --------------------------------------------------------

    task test_reset_behavior;
        begin
            $display("");
            $display("================================================");
            $display("TEST 7: RESET BEHAVIOUR");
            $display("================================================");

            reset_dut;

            check(
                completed_packets == 0,
                "Reset clears completed packet counter"
            );

            check(
                corrected_count == 0,
                "Reset clears all corrected-error counters"
            );

            check(
                uncorrectable_count == 0,
                "Reset clears all uncorrectable-error counters"
            );

            check(
                output_accepted_beats == 0,
                "Reset clears accepted output beat counter"
            );

            check(
                output_stall_cycles == 0,
                "Reset clears output stall counter"
            );

            check(
                fifo_empty == {PORTS{1'b1}},
                "Reset returns all four FIFOs to empty"
            );

            check(
                packet_locked == 1'b0,
                "Reset clears packet-lock state"
            );

            check(
                m_valid == 1'b0,
                "Reset prevents stale output-valid data"
            );
        end
    endtask

    // --------------------------------------------------------
    // MAIN TEST SEQUENCE
    // --------------------------------------------------------

    initial begin
        passed = 0;
        failed = 0;
        timeout_count = 0;

        arst_n = 1'b0;

        s_valid = 0;
        s_data = 0;
        s_metadata = 0;
        s_last = 0;

        m_ready = 1'b0;
        arb_mode = 1'b0;

        $display("");
        $display("================================================");
        $display(" INTELLIBUFFER STAGE 7 UNIFIED SYSTEM REGRESSION");
        $display("================================================");

        $display("Input clock periods : 10, 14, 18, 22 ns");
        $display("Output clock period: 12 ns");
        $display("Channels            : %0d", PORTS);
        $display("Data width          : %0d", DATA_WIDTH);
        $display("Metadata width      : %0d", META_WIDTH);
        $display("ECC codeword width  : 48");
        $display("FIFO depth/channel  : %0d", DEPTH);

        test_round_robin;
        test_fixed_priority;
        test_packet_lock;
        test_backpressure;
        test_single_bit_correction;
        test_double_bit_detection;
        test_reset_behavior;

        $display("");
        $display("================================================");
        $display(" STAGE 7 UNIFIED SYSTEM TEST RESULTS");
        $display("================================================");

        $display("Passed checks: %0d", passed);
        $display("Failed checks: %0d", failed);

        if (failed == 0) begin
            $display("");
            $display("[SUCCESS] ALL STAGE 7 SYSTEM TESTS PASSED");
        end
        else begin
            $display("");
            $display("[FAILURE] STAGE 7 SYSTEM TESTS FAILED");
            $fatal(1, "Stage 7 unified system regression failed.");
        end

        $display("================================================");
        $finish;
    end

    // --------------------------------------------------------
    // GLOBAL TIMEOUT
    // --------------------------------------------------------

    initial begin
        #500000;

        $display("[FAILURE] STAGE 7 GLOBAL TIMEOUT");
        $fatal(1, "Stage 7 simulation timeout.");
    end

endmodule
