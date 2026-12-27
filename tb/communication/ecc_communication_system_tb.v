`timescale 1ns/1ps

module ecc_communication_system_tb;

    localparam PORTS = 4;
    localparam DATA_WIDTH = 32;
    localparam META_WIDTH = 8;
    localparam ADDR_WIDTH = 4;
    localparam INDEX_WIDTH = 2;
    localparam COUNTER_WIDTH = 8;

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

    integer passed;
    integer failed;
    integer i;
    integer received_mask;
    integer received_count;
    integer timeout_count;

    intellibuffer_ecc_communication_top #(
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
        .uncorrectable_count(uncorrectable_count)
    );

    // Four independent input clocks.
    always #5  s_clk[0] = ~s_clk[0];
    always #7  s_clk[1] = ~s_clk[1];
    always #9  s_clk[2] = ~s_clk[2];
    always #11 s_clk[3] = ~s_clk[3];

    // Common output clock.
    always #6 m_clk = ~m_clk;

    // --------------------------------------------------------
    // SEND ONE STREAM WORD INTO A SELECTED CHANNEL
    // --------------------------------------------------------

    task send_word;
        input integer ch;
        input [31:0] data_value;
        input [7:0] metadata_value;
        input last_value;
        begin
            @(negedge s_clk[ch]);

            s_data[ch*DATA_WIDTH +: DATA_WIDTH] = data_value;
            s_metadata[ch*META_WIDTH +: META_WIDTH] = metadata_value;
            s_last[ch] = last_value;
            s_valid[ch] = 1'b1;

            while (s_ready[ch] !== 1'b1) begin
                @(negedge s_clk[ch]);
            end

            @(posedge s_clk[ch]);
            @(negedge s_clk[ch]);

            s_valid[ch] = 1'b0;
        end
    endtask

    // --------------------------------------------------------
    // RESET ALL DOMAINS
    // --------------------------------------------------------

    task reset_design;
        begin
            m_ready = 1'b0;
            arst_n = 1'b0;
            s_valid = 0;

            repeat (8) @(posedge m_clk);

            arst_n = 1'b1;

            repeat (12) @(posedge m_clk);
            repeat (4) @(posedge s_clk[3]);
        end
    endtask

    // --------------------------------------------------------
    // RECEIVE AND CHECK ONE OUTPUT WORD
    // --------------------------------------------------------

    task receive_expected;
        input [31:0] expected_data;
        input [7:0] expected_metadata;
        input expected_last;
        integer local_timeout;
        reg matched;
        begin
            local_timeout = 0;
            matched = 1'b0;

            while (!matched && local_timeout < 500) begin
                @(posedge m_clk);

                if (m_valid && m_ready) begin
                    if (
                        m_data === expected_data &&
                        m_metadata === expected_metadata &&
                        m_last === expected_last
                    ) begin
                        passed = passed + 1;
                        $display(
                            "[PASS] Output data=%h metadata=%h last=%b",
                            m_data, m_metadata, m_last
                        );
                    end
                    else begin
                        failed = failed + 1;
                        $display(
                            "[FAIL] Expected data=%h metadata=%h last=%b; got data=%h metadata=%h last=%b",
                            expected_data,
                            expected_metadata,
                            expected_last,
                            m_data,
                            m_metadata,
                            m_last
                        );
                    end

                    matched = 1'b1;
                end

                local_timeout = local_timeout + 1;
            end

            if (!matched) begin
                failed = failed + 1;
                $display("[FAIL] Output receive timeout.");
            end
        end
    endtask

    // --------------------------------------------------------
    // WAIT FOR A CHANNEL TO BECOME NONEMPTY
    // --------------------------------------------------------

    task wait_channel_nonempty;
        input integer ch;
        integer local_timeout;
        begin
            local_timeout = 0;

            while (fifo_empty[ch] !== 1'b0 && local_timeout < 300) begin
                @(posedge m_clk);
                local_timeout = local_timeout + 1;
            end

            if (fifo_empty[ch] !== 1'b0) begin
                $display("[FAIL] Channel %0d did not become nonempty.", ch);
                failed = failed + 1;
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 1: ALL FOUR CHANNELS, ROUND-ROBIN MODE
    // --------------------------------------------------------

    task test_four_channel_round_robin;
        begin
            $display("");
            $display("TEST 1: FOUR CHANNEL ROUND-ROBIN TRAFFIC");

            reset_design;

            arb_mode = 1'b0;
            m_ready = 1'b0;

            for (i = 0; i < PORTS; i = i + 1) begin
                send_word(
                    i,
                    32'hA5000000 + i,
                    i,
                    1'b1
                );
            end

            repeat (15) @(posedge m_clk);

            m_ready = 1'b1;

            received_mask = 0;
            received_count = 0;
            timeout_count = 0;

            while (received_count < PORTS && timeout_count < 1000) begin
                @(negedge m_clk);

                if (m_valid && m_ready) begin
                    if (
                        m_data >= 32'hA5000000 &&
                        m_data <= 32'hA5000003 &&
                        m_metadata == m_data[7:0] &&
                        m_last === 1'b1
                    ) begin
                        i = m_data - 32'hA5000000;

                        if ((received_mask & (1 << i)) == 0) begin
                            received_mask = received_mask | (1 << i);
                            received_count = received_count + 1;
                            passed = passed + 1;
                            $display("[PASS] Round-robin channel %0d delivered.", i);
                        end
                        else begin
                            failed = failed + 1;
                            $display("[FAIL] Duplicate channel word %0d.", i);
                        end
                    end
                    else begin
                        failed = failed + 1;
                        $display("[FAIL] Invalid four-channel output word.");
                    end
                end

                timeout_count = timeout_count + 1;
            end

            if (received_count == PORTS) begin
                passed = passed + 1;
                $display("[PASS] All four round-robin channels delivered.");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Round-robin receive timeout.");
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 2: FIXED-PRIORITY MODE
    // --------------------------------------------------------

    task test_fixed_priority;
        begin
            $display("");
            $display("TEST 2: FOUR CHANNEL FIXED-PRIORITY MODE");

            reset_design;

            arb_mode = 1'b1;
            m_ready = 1'b0;

            for (i = 0; i < PORTS; i = i + 1) begin
                send_word(
                    i,
                    32'hB6000000 + i,
                    8'h40 + i,
                    1'b1
                );
            end

            repeat (15) @(posedge m_clk);

            m_ready = 1'b1;

            received_mask = 0;
            received_count = 0;
            timeout_count = 0;

            while (received_count < PORTS && timeout_count < 1000) begin
                @(negedge m_clk);

                if (m_valid && m_ready) begin
                    if (
                        m_data >= 32'hB6000000 &&
                        m_data <= 32'hB6000003 &&
                        m_metadata == (8'h40 + m_data[1:0]) &&
                        m_last === 1'b1
                    ) begin
                        i = m_data - 32'hB6000000;

                        if ((received_mask & (1 << i)) == 0) begin
                            received_mask = received_mask | (1 << i);
                            received_count = received_count + 1;
                            passed = passed + 1;
                            $display("[PASS] Fixed-priority channel %0d delivered.", i);
                        end
                        else begin
                            failed = failed + 1;
                            $display("[FAIL] Duplicate fixed-priority word.");
                        end
                    end
                    else begin
                        failed = failed + 1;
                        $display("[FAIL] Invalid fixed-priority output.");
                    end
                end

                timeout_count = timeout_count + 1;
            end

            if (received_count == PORTS) begin
                passed = passed + 1;
                $display("[PASS] All four fixed-priority channels delivered.");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Fixed-priority receive timeout.");
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 3: SINGLE-BIT CORRECTION AND BACKPRESSURE
    // --------------------------------------------------------

    task test_single_bit_correction;
        reg [31:0] held_data;
        begin
            $display("");
            $display("TEST 3: SINGLE-BIT ECC CORRECTION AND BACKPRESSURE");

            reset_design;

            arb_mode = 1'b0;
            m_ready = 1'b0;

            send_word(0, 32'hC0DEC001, 8'h51, 1'b1);
            wait_channel_nonempty(0);

            // Simulation-only controlled fault injection.
            // Corrupt bit 5 in channel 0 FIFO entry 0.
            dut.communication_bank.ECC_CHANNELS[0]
                .channel_fifo.protected_stream_fifo
                .protected_storage.memory[0][5] =
                ~dut.communication_bank.ECC_CHANNELS[0]
                .channel_fifo.protected_stream_fifo
                .protected_storage.memory[0][5];

            repeat (4) @(posedge m_clk);

            if (m_valid !== 1'b1) begin
                failed = failed + 1;
                $display("[FAIL] Correctable word not presented as valid.");
            end
            else begin
                held_data = m_data;

                repeat (4) begin
                    @(negedge m_clk);

                    if (
                        m_valid !== 1'b1 ||
                        m_data !== held_data ||
                        m_data !== 32'hC0DEC001 ||
                        m_metadata !== 8'h51 ||
                        m_last !== 1'b1
                    ) begin
                        failed = failed + 1;
                        $display("[FAIL] Corrected output changed during backpressure.");
                    end
                end

                passed = passed + 1;
                $display("[PASS] Corrected data remained stable under backpressure.");
            end

            m_ready = 1'b1;

            receive_expected(32'hC0DEC001, 8'h51, 1'b1);

            repeat (3) @(posedge m_clk);

            if (corrected_count[0 +: COUNTER_WIDTH] == 1) begin
                passed = passed + 1;
                $display("[PASS] Channel 0 corrected counter incremented once.");
            end
            else begin
                failed = failed + 1;
                $display(
                    "[FAIL] Channel 0 corrected count expected 1, got %0d.",
                    corrected_count[0 +: COUNTER_WIDTH]
                );
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 4: DOUBLE-BIT DETECTION AND DISCARD
    // --------------------------------------------------------

    task test_double_bit_discard;
        begin
            $display("");
            $display("TEST 4: DOUBLE-BIT DETECTION AND DISCARD");

            reset_design;

            arb_mode = 1'b0;
            m_ready = 1'b0;

            send_word(0, 32'hD0B1E001, 8'h62, 1'b1);
            wait_channel_nonempty(0);

            // Simulation-only injection of two errors in one codeword.
            dut.communication_bank.ECC_CHANNELS[0]
                .channel_fifo.protected_stream_fifo
                .protected_storage.memory[0][5] =
                ~dut.communication_bank.ECC_CHANNELS[0]
                .channel_fifo.protected_stream_fifo
                .protected_storage.memory[0][5];

            dut.communication_bank.ECC_CHANNELS[0]
                .channel_fifo.protected_stream_fifo
                .protected_storage.memory[0][6] =
                ~dut.communication_bank.ECC_CHANNELS[0]
                .channel_fifo.protected_stream_fifo
                .protected_storage.memory[0][6];

            timeout_count = 0;

            while (
                uncorrectable_count[0 +: COUNTER_WIDTH] != 1 &&
                timeout_count < 300
            ) begin
                @(posedge m_clk);
                timeout_count = timeout_count + 1;
            end

            if (uncorrectable_count[0 +: COUNTER_WIDTH] == 1) begin
                passed = passed + 1;
                $display("[PASS] Channel 0 uncorrectable counter incremented.");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Uncorrectable event was not counted.");
            end

            repeat (8) @(posedge m_clk);

            if (fifo_empty[0] === 1'b1 && m_valid === 1'b0) begin
                passed = passed + 1;
                $display("[PASS] Uncorrectable FIFO word was discarded.");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Uncorrectable FIFO word was not discarded.");
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 5: COUNTER RESET
    // --------------------------------------------------------

    task test_counter_reset;
        begin
            $display("");
            $display("TEST 5: EVENT COUNTER RESET");

            reset_design;

            if (
                corrected_count === 0 &&
                uncorrectable_count === 0
            ) begin
                passed = passed + 1;
                $display("[PASS] All ECC event counters reset to zero.");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] ECC event counters did not reset.");
            end
        end
    endtask

    // --------------------------------------------------------
    // MAIN TEST SEQUENCE
    // --------------------------------------------------------

    initial begin
        passed = 0;
        failed = 0;

        arst_n = 1'b0;
        s_clk = 0;
        s_valid = 0;
        s_data = 0;
        s_metadata = 0;
        s_last = 0;

        m_clk = 0;
        m_ready = 0;
        arb_mode = 0;

        $display("");
        $display("====================================================");
        $display(" STAGE 6 - FOUR CHANNEL ECC COMMUNICATION TEST");
        $display("====================================================");

        $display("Channels          : %0d", PORTS);
        $display("Input clocks      : 4 independent clocks");
        $display("Output clock      : common read clock");
        $display("Stream width      : 41 bits");
        $display("Protected width   : 48 bits");
        $display("FIFO depth        : %0d", (1 << ADDR_WIDTH));

        test_four_channel_round_robin;
        test_fixed_priority;
        test_single_bit_correction;
        test_double_bit_discard;
        test_counter_reset;

        $display("");
        $display("====================================================");
        $display(" STAGE 6 INTEGRATION RESULTS");
        $display("====================================================");
        $display("Passed checks : %0d", passed);
        $display("Failed checks : %0d", failed);

        if (failed == 0) begin
            $display("");
            $display("[SUCCESS] FOUR-CHANNEL ECC INTEGRATION PASSED");
        end
        else begin
            $display("");
            $display("[FAILURE] ECC INTEGRATION REGRESSION FAILED");
        end

        $display("====================================================");
        $finish;
    end

    initial begin
        #500000;

        $display("[FAILURE] GLOBAL TESTBENCH TIMEOUT");
        $finish;
    end

endmodule
