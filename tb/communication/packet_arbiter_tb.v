`timescale 1ns/1ps

module packet_arbiter_tb;

    reg clk;
    reg rst_n;
    reg arb_mode;

    reg [3:0] channel_valid;
    wire [3:0] channel_ready;

    reg [127:0] channel_data;
    reg [31:0] channel_metadata;
    reg [3:0] channel_last;

    wire m_valid;
    reg m_ready;
    wire [31:0] m_data;
    wire [7:0] m_metadata;
    wire m_last;

    wire packet_locked;
    wire [1:0] selected_channel;

    integer passed;
    integer failed;
    integer i;

    packet_arbiter #(
        .PORTS(4),
        .DATA_WIDTH(32),
        .META_WIDTH(8),
        .INDEX_WIDTH(2)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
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

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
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

    task check_selection;
        input [1:0] expected;
        input [8*100-1:0] message;
        begin
            // Inspect the currently selected channel BEFORE
            // the next rising-edge handshake advances the pointer.
            #1;

            check(
                m_valid && selected_channel == expected,
                message
            );

            // Accept exactly this selected beat.
            @(posedge clk);
            #1;
        end
    endtask

    initial begin

        passed = 0;
        failed = 0;

        rst_n = 1'b0;
        arb_mode = 1'b0;

        channel_valid = 4'b0000;
        channel_data = 128'b0;
        channel_metadata = 32'b0;
        channel_last = 4'b1111;

        m_ready = 1'b0;

        repeat (3) @(posedge clk);

        @(negedge clk);
        rst_n = 1'b1;

        repeat (3) @(posedge clk);

        // ====================================================
        // TEST 1: ROUND-ROBIN FAIRNESS
        // ====================================================

        $display("");
        $display("========================================");
        $display("TEST 1: ROUND-ROBIN FAIRNESS");
        $display("========================================");

        @(negedge clk);

        arb_mode = 1'b0;
        channel_valid = 4'b1111;
        channel_last = 4'b1111;
        m_ready = 1'b1;

        check_selection(2'd0, "Round-robin selects channel 0");
        check_selection(2'd1, "Round-robin selects channel 1");
        check_selection(2'd2, "Round-robin selects channel 2");
        check_selection(2'd3, "Round-robin selects channel 3");
        check_selection(2'd0, "Round-robin wraps to channel 0");
        check_selection(2'd1, "Round-robin continues to channel 1");

        // ====================================================
        // TEST 2: FIXED PRIORITY
        // ====================================================

        $display("");
        $display("========================================");
        $display("TEST 2: FIXED PRIORITY");
        $display("========================================");

        @(negedge clk);

        arb_mode = 1'b1;
        channel_valid = 4'b1111;
        channel_last = 4'b1111;
        m_ready = 1'b1;

        check_selection(2'd0, "Fixed priority selects channel 0");
        check_selection(2'd0, "Channel 0 retains highest priority");
        check_selection(2'd0, "Channel 0 remains selected while requesting");

        // ====================================================
        // RESET BEFORE PACKET LOCK TESTS
        // ====================================================

        @(negedge clk);
        rst_n = 1'b0;
        channel_valid = 4'b0000;
        m_ready = 1'b0;

        repeat (3) @(posedge clk);

        @(negedge clk);
        rst_n = 1'b1;
        arb_mode = 1'b0;

        repeat (3) @(posedge clk);

        // ====================================================
        // TEST 3: PACKET LOCK ACQUISITION
        // ====================================================

        $display("");
        $display("========================================");
        $display("TEST 3: PACKET LOCK ACQUISITION");
        $display("========================================");

        @(negedge clk);

        channel_valid = 4'b0011;
        channel_last = 4'b0010;
        m_ready = 1'b1;

        #1;

        check(
            m_valid && selected_channel == 2'd0 && !m_last,
            "Channel 0 first non-EOP beat is selected"
        );

        @(posedge clk);
        #1;

        check(
            packet_locked && selected_channel == 2'd0,
            "Accepted non-EOP beat locks channel 0"
        );

        // ====================================================
        // TEST 4: LOCK RETENTION WHEN CHANNEL IS EMPTY
        // ====================================================

        $display("");
        $display("========================================");
        $display("TEST 4: LOCK RETENTION WHEN EMPTY");
        $display("========================================");

        @(negedge clk);

        // Channel 0 temporarily has no valid data.
        // Channel 1 is requesting.
        channel_valid = 4'b0010;
        channel_last = 4'b0010;
        m_ready = 1'b1;

        #1;

        check(
            packet_locked &&
            selected_channel == 2'd0 &&
            !m_valid,
            "Lock remains on channel 0 when its next beat is unavailable"
        );

        check(
            channel_ready == 4'b0000,
            "No other channel receives ready during the lock"
        );

        @(posedge clk);
        #1;

        check(
            packet_locked && selected_channel == 2'd0,
            "Unavailable beat does not release packet lock"
        );

        // ====================================================
        // TEST 5: DOWNSTREAM BACKPRESSURE
        // ====================================================

        $display("");
        $display("========================================");
        $display("TEST 5: DOWNSTREAM BACKPRESSURE");
        $display("========================================");

        @(negedge clk);

        channel_valid = 4'b0011;
        channel_last = 4'b0010;
        m_ready = 1'b0;

        #1;

        check(
            packet_locked &&
            selected_channel == 2'd0 &&
            m_valid &&
            !m_ready,
            "Locked channel remains selected during backpressure"
        );

        @(posedge clk);
        #1;

        check(
            packet_locked && selected_channel == 2'd0,
            "Backpressure does not release packet lock"
        );

        // Accept a middle beat. It must not release the lock.
        @(negedge clk);

        m_ready = 1'b1;
        channel_last = 4'b0010;

        #1;

        check(
            m_valid && !m_last && selected_channel == 2'd0,
            "Middle packet beat is selected on locked channel"
        );

        @(posedge clk);
        #1;

        check(
            packet_locked && selected_channel == 2'd0,
            "Accepted middle beat retains packet lock"
        );

        // ====================================================
        // TEST 6: EOP MUST BE ACCEPTED BEFORE UNLOCK
        // ====================================================

        $display("");
        $display("========================================");
        $display("TEST 6: ACCEPTED EOP RELEASE");
        $display("========================================");

        @(negedge clk);

        channel_valid = 4'b0011;
        channel_last = 4'b0001;
        m_ready = 1'b0;

        #1;

        check(
            packet_locked &&
            selected_channel == 2'd0 &&
            m_valid &&
            m_last &&
            !m_ready,
            "EOP is present but stalled by downstream backpressure"
        );

        @(posedge clk);
        #1;

        check(
            packet_locked && selected_channel == 2'd0,
            "Unaccepted EOP does not release packet lock"
        );

        // Now accept the EOP beat.
        @(negedge clk);

        m_ready = 1'b1;

        #1;

        check(
            m_valid && m_last && selected_channel == 2'd0,
            "EOP beat is ready for acceptance on locked channel"
        );

        @(posedge clk);
        #1;

        check(
            !packet_locked,
            "Packet lock releases after accepted EOP"
        );

        // Round-robin advanced on the first accepted beat.
        // Channel 1 should now win.
        @(negedge clk);

        channel_valid = 4'b0010;
        channel_last = 4'b0010;
        m_ready = 1'b1;

        #1;

        check(
            m_valid && selected_channel == 2'd1,
            "Round-robin selects channel 1 after channel 0 packet completes"
        );

        // ====================================================
        // FINAL RESULTS
        // ====================================================

        $display("");
        $display("========================================");
        $display("PACKET ARBITER TEST SUMMARY");
        $display("========================================");

        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0) begin
            $display("[SUCCESS] ALL PACKET ARBITER TESTS PASSED");
        end
        else begin
            $display("[FAILURE] PACKET ARBITER TESTS FAILED");
            $fatal(1, "Packet arbiter verification failed.");
        end

        $finish;
    end

endmodule
