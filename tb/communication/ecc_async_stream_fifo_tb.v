`timescale 1ns/1ps

module ecc_async_stream_fifo_tb;

    // --------------------------------------------------------
    // CONFIGURATION
    // --------------------------------------------------------

    localparam DATA_WIDTH = 32;
    localparam META_WIDTH = 8;
    localparam ADDR_WIDTH = 4;
    localparam DEPTH = (1 << ADDR_WIDTH);

    // --------------------------------------------------------
    // CLOCKS AND RESET
    // --------------------------------------------------------

    reg s_clk;
    reg m_clk;
    reg arst_n;

    // Independent clocks:
    // Write clock period = 10 ns
    // Read clock period  = 14 ns

    initial begin
        s_clk = 1'b0;
        forever #5 s_clk = ~s_clk;
    end

    initial begin
        m_clk = 1'b0;
        forever #7 m_clk = ~m_clk;
    end

    // --------------------------------------------------------
    // INPUT STREAM
    // --------------------------------------------------------

    reg s_valid;
    wire s_ready;

    reg [DATA_WIDTH-1:0] s_data;
    reg [META_WIDTH-1:0] s_metadata;
    reg s_last;

    // --------------------------------------------------------
    // OUTPUT STREAM
    // --------------------------------------------------------

    wire m_valid;
    reg m_ready;

    wire [DATA_WIDTH-1:0] m_data;
    wire [META_WIDTH-1:0] m_metadata;
    wire m_last;

    // --------------------------------------------------------
    // FIFO STATUS
    // --------------------------------------------------------

    wire fifo_full;
    wire fifo_empty;

    wire corrected_error;
    wire uncorrectable_error;

    // --------------------------------------------------------
    // TEST COUNTERS
    // --------------------------------------------------------

    integer passed;
    integer failed;

    integer corrected_events;
    integer uncorrectable_events;

    integer timeout_count;
    integer i;

    reg [DATA_WIDTH-1:0] expected_data;
    reg [META_WIDTH-1:0] expected_metadata;
    reg expected_last;

    // --------------------------------------------------------
    // DUT
    // --------------------------------------------------------

    ecc_async_stream_fifo #(
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH)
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

        .fifo_full(fifo_full),
        .fifo_empty(fifo_empty),

        .corrected_error(corrected_error),
        .uncorrectable_error(uncorrectable_error)
    );

    // --------------------------------------------------------
    // EVENT MONITORS
    // --------------------------------------------------------

    always @(posedge m_clk) begin
        if (arst_n) begin
            if (corrected_error)
                corrected_events = corrected_events + 1;

            if (uncorrectable_error)
                uncorrectable_events = uncorrectable_events + 1;
        end
    end

    // --------------------------------------------------------
    // RESET TASK
    // --------------------------------------------------------

    task reset_dut;
        begin
            @(negedge s_clk);

            arst_n = 1'b0;
            s_valid = 1'b0;
            m_ready = 1'b0;

            s_data = 0;
            s_metadata = 0;
            s_last = 0;

            repeat (4) @(posedge s_clk);
            repeat (4) @(posedge m_clk);

            @(negedge m_clk);
            arst_n = 1'b1;

            repeat (5) @(posedge s_clk);
            repeat (5) @(posedge m_clk);
        end
    endtask

    // --------------------------------------------------------
    // WRITE TASK
    // --------------------------------------------------------

    task send_word;
        input [DATA_WIDTH-1:0] data_value;
        input [META_WIDTH-1:0] metadata_value;
        input last_value;

        integer wait_cycles;

        begin
            wait_cycles = 0;

            @(negedge s_clk);

            s_data = data_value;
            s_metadata = metadata_value;
            s_last = last_value;
            s_valid = 1'b1;

            while (!s_ready && wait_cycles < 100) begin
                @(negedge s_clk);
                wait_cycles = wait_cycles + 1;
            end

            if (!s_ready) begin
                failed = failed + 1;
                $display("[FAIL] Write timeout: FIFO not ready");
                s_valid = 1'b0;
            end
            else begin
                @(posedge s_clk);
                @(negedge s_clk);
                s_valid = 1'b0;
            end
        end
    endtask

    // --------------------------------------------------------
    // WAIT FOR OUTPUT VALID
    // --------------------------------------------------------

    task wait_for_valid;
        integer wait_cycles;

        begin
            wait_cycles = 0;

            while (!m_valid && wait_cycles < 100) begin
                @(negedge m_clk);
                wait_cycles = wait_cycles + 1;
            end

            if (!m_valid) begin
                failed = failed + 1;
                $display("[FAIL] Read timeout: output never became valid");
            end
        end
    endtask

    // --------------------------------------------------------
    // WAIT FOR FIFO EMPTY
    // --------------------------------------------------------

    task wait_for_empty;
        integer wait_cycles;

        begin
            wait_cycles = 0;

            while (!fifo_empty && wait_cycles < 100) begin
                @(negedge m_clk);
                wait_cycles = wait_cycles + 1;
            end

            if (!fifo_empty) begin
                failed = failed + 1;
                $display("[FAIL] FIFO did not become empty");
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 1: CLEAN PACKET TRANSFER
    // --------------------------------------------------------

    task test_clean_transfer;
        begin
            $display("");
            $display("TEST 1: CLEAN PACKET TRANSFER");

            reset_dut;

            m_ready = 1'b1;

            expected_data = 32'hA1B2C3D4;
            expected_metadata = 8'h5A;
            expected_last = 1'b1;

            send_word(
                expected_data,
                expected_metadata,
                expected_last
            );

            wait_for_valid;

            if (
                m_data === expected_data &&
                m_metadata === expected_metadata &&
                m_last === expected_last
            ) begin
                @(posedge m_clk);
                passed = passed + 1;
                $display("[PASS] Clean packet preserved");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Clean packet data mismatch");
                $display("Expected data=%h metadata=%h last=%b",
                    expected_data, expected_metadata, expected_last);
                $display("Actual   data=%h metadata=%h last=%b",
                    m_data, m_metadata, m_last);
            end

            wait_for_empty;
        end
    endtask

    // --------------------------------------------------------
    // TEST 2: SINGLE-BIT ERROR CORRECTION
    // --------------------------------------------------------

    task test_single_bit_correction;
        begin
            $display("");
            $display("TEST 2: SINGLE-BIT ERROR CORRECTION");

            reset_dut;

            // Hold the output until fault injection is complete.
            m_ready = 1'b0;

            expected_data = 32'h12345678;
            expected_metadata = 8'hA5;
            expected_last = 1'b1;

            send_word(
                expected_data,
                expected_metadata,
                expected_last
            );

            // The first write after reset uses memory address zero.
            // Flip one stored codeword bit for simulation only.
            dut.protected_storage.memory[0][5] =
                ~dut.protected_storage.memory[0][5];

            wait_for_valid;

            if (
                m_data === expected_data &&
                m_metadata === expected_metadata &&
                m_last === expected_last
            ) begin

                if (corrected_error !== 1'b0) begin
                    failed = failed + 1;
                    $display("[FAIL] Correction event asserted before ready");
                end

                m_ready = 1'b1;

                @(posedge m_clk);
                @(negedge m_clk);

                if (corrected_events == 1) begin
                    passed = passed + 1;
                    $display("[PASS] Single-bit error corrected");
                end
                else begin
                    failed = failed + 1;
                    $display("[FAIL] Correction event count incorrect");
                end
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Single-bit correction data mismatch");
            end

            wait_for_empty;
        end
    endtask

    // --------------------------------------------------------
    // TEST 3: DOUBLE-BIT ERROR DETECTION AND DISCARD
    // --------------------------------------------------------

    task test_double_bit_discard;
        integer wait_cycles;

        begin
            $display("");
            $display("TEST 3: DOUBLE-BIT ERROR DETECTION AND DISCARD");

            reset_dut;

            m_ready = 1'b0;

            send_word(
                32'hDEADBEEF,
                8'hCC,
                1'b1
            );

            // Inject two errors into the stored codeword.
            dut.protected_storage.memory[0][5] =
                ~dut.protected_storage.memory[0][5];

            dut.protected_storage.memory[0][6] =
                ~dut.protected_storage.memory[0][6];

            wait_cycles = 0;

            while (
                !uncorrectable_error &&
                wait_cycles < 100
            ) begin
                @(negedge m_clk);
                wait_cycles = wait_cycles + 1;
            end

            if (!uncorrectable_error) begin
                failed = failed + 1;
                $display("[FAIL] Double-bit error was not detected");
            end
            else begin
                if (m_valid !== 1'b0) begin
                    failed = failed + 1;
                    $display("[FAIL] Uncorrectable word exposed as valid");
                end

                // The FIFO automatically consumes this bad word.
                @(posedge m_clk);
                @(negedge m_clk);

                if (
                    uncorrectable_events == 1 &&
                    fifo_empty === 1'b1
                ) begin
                    passed = passed + 1;
                    $display("[PASS] Double-bit error detected and discarded");
                end
                else begin
                    failed = failed + 1;
                    $display("[FAIL] Uncorrectable discard verification failed");
                end
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 4: DOWNSTREAM BACKPRESSURE
    // --------------------------------------------------------

    task test_backpressure;
        reg [DATA_WIDTH-1:0] held_data;
        reg [META_WIDTH-1:0] held_metadata;
        reg held_last;

        begin
            $display("");
            $display("TEST 4: DOWNSTREAM BACKPRESSURE");

            reset_dut;

            m_ready = 1'b0;

            expected_data = 32'hCAFEBABE;
            expected_metadata = 8'h77;
            expected_last = 1'b1;

            send_word(
                expected_data,
                expected_metadata,
                expected_last
            );

            wait_for_valid;

            held_data = m_data;
            held_metadata = m_metadata;
            held_last = m_last;

            repeat (4) begin
                @(posedge m_clk);

                if (
                    m_valid !== 1'b1 ||
                    m_data !== held_data ||
                    m_metadata !== held_metadata ||
                    m_last !== held_last
                ) begin
                    failed = failed + 1;
                    $display("[FAIL] Output changed during backpressure");
                end
            end

            if (
                held_data === expected_data &&
                held_metadata === expected_metadata &&
                held_last === expected_last
            ) begin
                m_ready = 1'b1;

                @(posedge m_clk);
                wait_for_empty;

                passed = passed + 1;
                $display("[PASS] Output remained stable during backpressure");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Backpressure data mismatch");
            end
        end
    endtask

    // --------------------------------------------------------
    // TEST 5: FIFO FULL AND BACKPRESSURE
    // --------------------------------------------------------

    task test_fifo_full;
        begin
            $display("");
            $display("TEST 5: FIFO FULL AND BACKPRESSURE");

            reset_dut;

            m_ready = 1'b0;

            for (i = 0; i < DEPTH; i = i + 1) begin
                send_word(
                    32'hA5000000 + i,
                    i[7:0],
                    (i == DEPTH-1)
                );
            end

            repeat (2) @(posedge s_clk);
            @(negedge s_clk);

            if (
                fifo_full === 1'b1 &&
                s_ready === 1'b0
            ) begin
                passed = passed + 1;
                $display("[PASS] FIFO full blocks additional writes");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] FIFO full condition incorrect");
            end

            // Drain and verify every stored word in order.
            m_ready = 1'b1;

            for (i = 0; i < DEPTH; i = i + 1) begin

                wait_for_valid;

                if (
                    m_data !== (32'hA5000000 + i) ||
                    m_metadata !== i[7:0] ||
                    m_last !== (i == DEPTH-1)
                ) begin
                    failed = failed + 1;
                    $display("[FAIL] FIFO data/order mismatch at index %0d", i);
                end

                // Allow the FIFO read-pointer nonblocking update
                // to settle before checking the next output word.
                @(posedge m_clk);
                @(negedge m_clk);
            end

            wait_for_empty;

            if (fifo_empty === 1'b1) begin
                passed = passed + 1;
                $display("[PASS] FIFO drained and returned to empty");
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] FIFO empty status incorrect after drain");
            end
        end
    endtask

    // --------------------------------------------------------
    // MAIN TEST SEQUENCE
    // --------------------------------------------------------

    initial begin

        passed = 0;
        failed = 0;

        corrected_events = 0;
        uncorrectable_events = 0;

        arst_n = 1'b0;

        s_valid = 1'b0;
        s_data = 0;
        s_metadata = 0;
        s_last = 0;

        m_ready = 1'b0;

        $display("");
        $display("================================================");
        $display(" STAGE 6 - ECC ASYNCHRONOUS STREAM FIFO TEST");
        $display("================================================");

        $display("Write clock period: 10 ns");
        $display("Read clock period : 14 ns");
        $display("FIFO depth        : %0d", DEPTH);
        $display("ECC word width    : 48 bits");

        test_clean_transfer;
        test_single_bit_correction;
        test_double_bit_discard;
        test_backpressure;
        test_fifo_full;

        // ----------------------------------------------------
        // FINAL REPORT
        // ----------------------------------------------------

        $display("");
        $display("================================================");
        $display(" STAGE 6 ECC FIFO TEST RESULTS");
        $display("================================================");

        $display("Passed tests              : %0d", passed);
        $display("Failed tests              : %0d", failed);
        $display("Corrected error events    : %0d", corrected_events);
        $display("Uncorrectable error events: %0d", uncorrectable_events);

        if (
            failed == 0 &&
            passed == 6 &&
            corrected_events == 1 &&
            uncorrectable_events == 1
        ) begin
            $display("");
            $display("[SUCCESS] ALL ECC FIFO TESTS PASSED");
        end
        else begin
            $display("");
            $display("[FAILURE] ECC FIFO VERIFICATION FAILED");
        end

        $display("================================================");

        $finish;
    end

    // --------------------------------------------------------
    // GLOBAL TIMEOUT
    // --------------------------------------------------------

    initial begin
        #200000;

        $display("[FAILURE] GLOBAL SIMULATION TIMEOUT");
        $finish;
    end

endmodule
