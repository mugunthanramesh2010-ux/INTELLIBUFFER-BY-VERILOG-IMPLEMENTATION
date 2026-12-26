`timescale 1ns/1ps

module stage3_performance_tb;

    reg clk;
    reg reset;

    // Burst controller signals
    reg start_valid;
    reg [8:0] burst_length;
    wire start_ready;
    wire start_accept;

    reg transfer_valid;
    reg sink_ready;
    wire transfer_ready;
    wire beat_last;
    wire burst_busy;
    wire burst_done;
    wire config_error;
    wire [8:0] transferred_count;

    // Performance monitor signals
    reg [8:0] occupancy;

    reg write_request;
    reg write_accept;

    reg read_request;
    reg read_accept;

    wire [31:0] active_cycles;
    wire [31:0] accepted_writes;
    wire [31:0] accepted_reads;
    wire [31:0] write_stall_cycles;
    wire [31:0] read_stall_cycles;
    wire [31:0] rejected_writes;
    wire [31:0] rejected_reads;
    wire [8:0] maximum_occupancy;

    integer passed;
    integer failed;

    fifo_burst_controller #(
        .COUNT_WIDTH(9)
    ) burst_controller (
        .clk(clk),
        .reset(reset),

        .start_valid(start_valid),
        .burst_length(burst_length),
        .start_ready(start_ready),
        .start_accept(start_accept),

        .transfer_valid(transfer_valid),
        .sink_ready(sink_ready),
        .transfer_ready(transfer_ready),

        .beat_last(beat_last),
        .busy(burst_busy),
        .done(burst_done),
        .config_error(config_error),

        .transferred_count(transferred_count)
    );

    fifo_performance_monitor #(
        .OCC_WIDTH(9),
        .COUNTER_WIDTH(32)
    ) performance_monitor (
        .clk(clk),
        .reset(reset),

        .occupancy(occupancy),

        .write_request(write_request),
        .write_accept(write_accept),

        .read_request(read_request),
        .read_accept(read_accept),

        .active_cycles(active_cycles),
        .accepted_writes(accepted_writes),
        .accepted_reads(accepted_reads),

        .write_stall_cycles(write_stall_cycles),
        .read_stall_cycles(read_stall_cycles),

        .rejected_writes(rejected_writes),
        .rejected_reads(rejected_reads),

        .maximum_occupancy(maximum_occupancy)
    );

    always #5 clk = ~clk;

    task check;
        input condition;
        input [8*80-1:0] message;

        begin
            if (condition) begin
                passed = passed + 1;
                $display("[PASS] %0s", message);
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] %0s", message);
            end
        end
    endtask

    initial begin

        clk = 0;
        reset = 1;

        start_valid = 0;
        burst_length = 0;
        transfer_valid = 0;
        sink_ready = 0;

        occupancy = 0;
        write_request = 0;
        write_accept = 0;
        read_request = 0;
        read_accept = 0;

        passed = 0;
        failed = 0;

        // Reset
        repeat (2) @(posedge clk);
        #1;
        reset = 0;

        // -------------------------------------------------
        // TEST 1: Controller is initially idle
        // -------------------------------------------------

        #1;
        check(start_ready && !burst_busy,
              "Burst controller starts idle");

        // -------------------------------------------------
        // TEST 2: Reject zero-length burst
        // -------------------------------------------------

        @(negedge clk);
        start_valid = 1;
        burst_length = 0;

        @(posedge clk);
        #1;

        check(config_error && !burst_busy,
              "Zero-length burst rejected");

        @(negedge clk);
        start_valid = 0;

        // -------------------------------------------------
        // TEST 3: Start a three-beat burst
        // -------------------------------------------------

        @(negedge clk);
        start_valid = 1;
        burst_length = 3;

        @(posedge clk);
        #1;

        check(burst_busy && transferred_count == 0,
              "Three-beat burst starts successfully");

        @(negedge clk);
        start_valid = 0;

        // -------------------------------------------------
        // TEST 4: Accept first beat
        // -------------------------------------------------

        transfer_valid = 1;
        sink_ready = 1;

        @(posedge clk);
        #1;

        check(transferred_count == 1 && burst_busy,
              "First burst beat accepted");

        // -------------------------------------------------
        // TEST 5: Backpressure pauses transfer
        // -------------------------------------------------

        @(negedge clk);
        sink_ready = 0;

        @(posedge clk);
        #1;

        check(transferred_count == 1 && burst_busy,
              "Backpressure pauses burst counter");

        // -------------------------------------------------
        // TEST 6: Accept second beat
        // -------------------------------------------------

        @(negedge clk);
        sink_ready = 1;

        @(posedge clk);
        #1;

        check(transferred_count == 2 && burst_busy,
              "Second burst beat accepted");

        // -------------------------------------------------
        // TEST 7: Detect final beat before accepting it
        // -------------------------------------------------

        @(negedge clk);
        #1;

        check(beat_last,
              "Final burst beat identified");

        // -------------------------------------------------
        // TEST 8: Complete burst
        // -------------------------------------------------

        @(posedge clk);
        #1;

        check(burst_done && !burst_busy &&
              transferred_count == 3,
              "Burst completes after three accepted beats");

        @(negedge clk);
        transfer_valid = 0;
        sink_ready = 0;

        // -------------------------------------------------
        // PERFORMANCE MONITOR TESTS
        // -------------------------------------------------

        // Cycle 1: accepted write, blocked read.
        @(negedge clk);
        occupancy = 3;

        write_request = 1;
        write_accept = 1;

        read_request = 1;
        read_accept = 0;

        @(posedge clk);
        #1;

        // Cycle 2: blocked write, accepted read.
        @(negedge clk);
        occupancy = 5;

        write_request = 1;
        write_accept = 0;

        read_request = 1;
        read_accept = 1;

        @(posedge clk);
        #1;

        // Cycle 3: no requests.
        @(negedge clk);
        occupancy = 2;

        write_request = 0;
        write_accept = 0;

        read_request = 0;
        read_accept = 0;

        @(posedge clk);
        #1;

        // -------------------------------------------------
        // TEST 9: Active cycles
        // -------------------------------------------------

        check(active_cycles == 9,
              "Active cycle counter records nine cycles");

        // -------------------------------------------------
        // TEST 10: Accepted writes
        // -------------------------------------------------

        check(accepted_writes == 1,
              "Accepted write counter is correct");

        // -------------------------------------------------
        // TEST 11: Accepted reads
        // -------------------------------------------------

        check(accepted_reads == 1,
              "Accepted read counter is correct");

        // -------------------------------------------------
        // TEST 12: Write stalls
        // -------------------------------------------------

        check(write_stall_cycles == 1,
              "Write stall counter is correct");

        // -------------------------------------------------
        // TEST 13: Read stalls
        // -------------------------------------------------

        check(read_stall_cycles == 1,
              "Read stall counter is correct");

        // -------------------------------------------------
        // TEST 14: Rejected writes
        // -------------------------------------------------

        check(rejected_writes == 1,
              "Rejected write counter is correct");

        // -------------------------------------------------
        // TEST 15: Rejected reads
        // -------------------------------------------------

        check(rejected_reads == 1,
              "Rejected read counter is correct");

        // -------------------------------------------------
        // TEST 16: Maximum occupancy
        // -------------------------------------------------

        check(maximum_occupancy == 5,
              "Maximum occupancy records the peak value");

        // -------------------------------------------------
        // FINAL SUMMARY
        // -------------------------------------------------

        $display("");
        $display("========================================");
        $display(" INTELLIBUFFER STAGE 3 TEST SUMMARY");
        $display("========================================");
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0)
            $display("[SUCCESS] ALL STAGE 3 TESTS PASSED");
        else
            $display("[FAILURE] STAGE 3 TESTS FAILED");

        $display("========================================");

        $finish;

    end

endmodule