`timescale 1ns/1ps

module fifo_ecc_integration_tb;

    localparam DATA_WIDTH = 32;
    localparam DEPTH = 8;
    localparam ADDR_WIDTH = 3;
    localparam OCC_WIDTH = 4;
    localparam CODE_WIDTH = 39;
    localparam COUNTER_WIDTH = 16;

    reg clk = 0;
    reg reset = 1;

    reg write_request = 0;
    reg [DATA_WIDTH-1:0] write_data = 0;

    wire write_accept;

    reg read_request = 0;

    wire read_valid;
    wire [DATA_WIDTH-1:0] read_data;
    wire read_accept;

    reg [OCC_WIDTH-1:0] almost_full_threshold = 7;
    reg [OCC_WIDTH-1:0] almost_empty_threshold = 1;

    wire full;
    wire empty;
    wire almost_full;
    wire almost_empty;

    wire [OCC_WIDTH-1:0] occupancy;

    wire overflow_pulse;
    wire underflow_pulse;

    wire corrected_error_pulse;
    wire uncorrectable_error_pulse;

    wire decoder_corrected;
    wire decoder_uncorrectable;

    wire [5:0] syndrome;

    wire [COUNTER_WIDTH-1:0] corrected_error_count;
    wire [COUNTER_WIDTH-1:0] uncorrectable_error_count;

    reg fault_inject_valid = 0;
    reg [ADDR_WIDTH-1:0] fault_inject_address = 0;
    reg [5:0] fault_inject_bit_index = 0;

    wire fault_inject_accept;

    wire [COUNTER_WIDTH-1:0] injected_fault_count;

    wire [ADDR_WIDTH-1:0] write_pointer;
    wire [ADDR_WIDTH-1:0] read_pointer;

    wire recovery_event_pulse;
    wire [COUNTER_WIDTH-1:0] recovery_event_count;

    integer passed = 0;
    integer failed = 0;

    always #5 clk = ~clk;

    // --------------------------------------------
    // DEVICE UNDER TEST
    // --------------------------------------------

    fifo_ecc_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .OCC_WIDTH(OCC_WIDTH),
        .CODE_WIDTH(CODE_WIDTH),
        .COUNTER_WIDTH(COUNTER_WIDTH)
    ) dut (
        .clk(clk),
        .reset(reset),

        .write_request(write_request),
        .write_data(write_data),
        .write_accept(write_accept),

        .read_request(read_request),
        .read_valid(read_valid),
        .read_data(read_data),
        .read_accept(read_accept),

        .almost_full_threshold(almost_full_threshold),
        .almost_empty_threshold(almost_empty_threshold),

        .full(full),
        .empty(empty),
        .almost_full(almost_full),
        .almost_empty(almost_empty),

        .occupancy(occupancy),

        .overflow_pulse(overflow_pulse),
        .underflow_pulse(underflow_pulse),

        .corrected_error_pulse(corrected_error_pulse),
        .uncorrectable_error_pulse(uncorrectable_error_pulse),

        .decoder_corrected(decoder_corrected),
        .decoder_uncorrectable(decoder_uncorrectable),

        .syndrome(syndrome),

        .corrected_error_count(corrected_error_count),
        .uncorrectable_error_count(uncorrectable_error_count),

        .fault_inject_valid(fault_inject_valid),
        .fault_inject_address(fault_inject_address),
        .fault_inject_bit_index(fault_inject_bit_index),

        .fault_inject_accept(fault_inject_accept),
        .injected_fault_count(injected_fault_count),

        .write_pointer(write_pointer),
        .read_pointer(read_pointer),

        .recovery_event_pulse(recovery_event_pulse),
        .recovery_event_count(recovery_event_count)
    );

    // --------------------------------------------
    // CHECK TASK
    // --------------------------------------------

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

    // --------------------------------------------
    // WRITE TASK
    // --------------------------------------------

    task write_word;

        input [DATA_WIDTH-1:0] value;

        begin

            @(negedge clk);

            write_data = value;
            write_request = 1;

            #1;

            if (write_accept !== 1'b1) begin

                $display("[FAIL] Write request was not accepted");

                failed = failed + 1;

            end

            @(posedge clk);

            #1;

            write_request = 0;

        end

    endtask

    // --------------------------------------------
    // READ TASK
    // --------------------------------------------

    task read_word;

        input [DATA_WIDTH-1:0] expected;

        begin

            @(negedge clk);

            read_request = 1;

            #1;

            check(
                read_valid && read_accept,
                "FIFO presents a valid readable word"
            );

            check(
                read_data === expected,
                "FIFO returns the expected corrected data"
            );

            @(posedge clk);

            #1;

            read_request = 0;

        end

    endtask

    // --------------------------------------------
    // FAULT INJECTION TASK
    // --------------------------------------------

    task inject_bit;

        input [ADDR_WIDTH-1:0] address;
        input [5:0] bit_index;

        begin

            @(negedge clk);

            fault_inject_address = address;
            fault_inject_bit_index = bit_index;
            fault_inject_valid = 1;

            #1;

            check(
                fault_inject_accept,
                "Fault injection request is accepted"
            );

            @(posedge clk);

            #1;

            fault_inject_valid = 0;

        end

    endtask

    // --------------------------------------------
    // MAIN TEST
    // --------------------------------------------

    initial begin

        $display("========================================");
        $display(" INTELLIBUFFER ECC FIFO INTEGRATION TEST");
        $display("========================================");

        // RESET

        repeat (3) @(posedge clk);

        #1;

        reset = 0;

        @(posedge clk);

        #1;

        check(
            empty && occupancy == 0,
            "Reset initializes ECC FIFO as empty"
        );

        check(
            corrected_error_count == 0 &&
            uncorrectable_error_count == 0,
            "Reset clears ECC error counters"
        );

        // ----------------------------------------
        // WRITE THREE WORDS
        // ----------------------------------------

        write_word(32'hA1000001);

        write_word(32'hA1000002);

        write_word(32'hA1000003);

        check(
            occupancy == 3,
            "Three encoded words are stored"
        );

        check(
            write_pointer == 3,
            "Write pointer advances for three words"
        );

        // ----------------------------------------
        // SINGLE-BIT FAULT IN WORD ZERO
        // ----------------------------------------

        inject_bit(0, 5);

        check(
            injected_fault_count == 1,
            "Single-bit fault injection is counted"
        );

        check(
            decoder_corrected && !decoder_uncorrectable,
            "Decoder identifies a correctable single-bit error"
        );

        read_word(32'hA1000001);

        check(
            corrected_error_pulse,
            "Corrected read produces an error pulse"
        );

        check(
            corrected_error_count == 1,
            "Corrected error counter increments"
        );

        check(
            recovery_event_count == 1,
            "Successful correction records recovery event"
        );

        check(
            occupancy == 2,
            "Corrected read removes one FIFO word"
        );

        // ----------------------------------------
        // DOUBLE-BIT FAULT IN WORD ONE
        // ----------------------------------------

        inject_bit(1, 3);

        inject_bit(1, 8);

        check(
            injected_fault_count == 3,
            "Both double-bit fault injections are counted"
        );

        check(
            decoder_uncorrectable,
            "Decoder identifies the double-bit error"
        );

        // Attempt to read the corrupted word.

        @(negedge clk);

        read_request = 1;

        #1;

        check(
            !read_valid && !read_accept,
            "Uncorrectable word is blocked from FIFO output"
        );

        check(
            read_data == 0,
            "Uncorrectable data is not released"
        );

        @(posedge clk);

        #1;

        read_request = 0;

        check(
            uncorrectable_error_pulse,
            "Uncorrectable read produces error pulse"
        );

        check(
            uncorrectable_error_count == 1,
            "Uncorrectable error counter increments"
        );

        check(
            occupancy == 2 && read_pointer == 1,
            "Blocked read preserves FIFO data and pointer"
        );

        // ----------------------------------------
        // REPAIR DOUBLE-BIT FAULT
        // ----------------------------------------

        // Flip the same two positions again.
        // This restores the original stored codeword.

        inject_bit(1, 3);

        inject_bit(1, 8);

        check(
            injected_fault_count == 5,
            "Repair injections are counted"
        );

        check(
            !decoder_uncorrectable &&
            !decoder_corrected,
            "Restored codeword passes ECC checks"
        );

        // ----------------------------------------
        // RETRY THE PREVIOUSLY BLOCKED READ
        // ----------------------------------------

        read_word(32'hA1000002);

        check(
            occupancy == 1,
            "Repaired word is successfully removed"
        );

        check(
            read_pointer == 2,
            "Read pointer advances after successful retry"
        );

        // ----------------------------------------
        // READ FINAL CLEAN WORD
        // ----------------------------------------

        read_word(32'hA1000003);

        check(
            empty && occupancy == 0,
            "FIFO becomes empty after final read"
        );

        // ----------------------------------------
        // FINAL COUNTER CHECKS
        // ----------------------------------------

        check(
            corrected_error_count == 1,
            "Final corrected error count is one"
        );

        check(
            uncorrectable_error_count == 1,
            "Final uncorrectable error count is one"
        );

        check(
            injected_fault_count == 5,
            "Final injected fault count is five"
        );

        check(
            recovery_event_count == 1,
            "Final recovery event count is one"
        );

        // ----------------------------------------
        // FINAL REPORT
        // ----------------------------------------

        $display("");
        $display("========================================");
        $display(" ECC FIFO INTEGRATION TEST SUMMARY");
        $display("========================================");

        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0)
            $display("[SUCCESS] ALL ECC FIFO TESTS PASSED");

        else
            $display("[FAILURE] ECC FIFO TESTS FAILED");

        $display("========================================");

        $finish;

    end

    // --------------------------------------------
    // TIMEOUT
    // --------------------------------------------

    initial begin

        #20000;

        $display("[TIMEOUT] ECC FIFO simulation timeout");

        $finish;

    end

endmodule