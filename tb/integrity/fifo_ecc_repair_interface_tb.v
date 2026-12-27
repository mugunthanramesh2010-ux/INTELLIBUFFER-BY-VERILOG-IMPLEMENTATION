`timescale 1ns/1ps

module fifo_ecc_repair_interface_tb;

    localparam DATA_WIDTH = 32;
    localparam DEPTH = 10;
    localparam ADDR_WIDTH = 4;
    localparam OCC_WIDTH = 5;
    localparam CODE_WIDTH = 39;
    localparam COUNTER_WIDTH = 32;

    reg clk = 0;
    reg reset = 1;

    reg write_request = 0;
    reg [DATA_WIDTH-1:0] write_data = 0;
    wire write_accept;

    reg read_request = 0;
    wire read_valid;
    wire [DATA_WIDTH-1:0] read_data;
    wire read_accept;

    reg [OCC_WIDTH-1:0] almost_full_threshold = 8;
    reg [OCC_WIDTH-1:0] almost_empty_threshold = 2;

    wire full, empty, almost_full, almost_empty;
    wire [OCC_WIDTH-1:0] occupancy;
    wire overflow_pulse, underflow_pulse;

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

    reg repair_valid = 0;
    reg [ADDR_WIDTH-1:0] repair_address = 0;
    reg [DATA_WIDTH-1:0] repair_data = 0;
    wire repair_accept;

    wire repair_event_pulse;
    wire repair_rejected_pulse;
    wire [COUNTER_WIDTH-1:0] repair_count;
    wire [COUNTER_WIDTH-1:0] repair_rejected_count;

    wire [ADDR_WIDTH-1:0] write_pointer;
    wire [ADDR_WIDTH-1:0] read_pointer;

    wire recovery_event_pulse;
    wire [COUNTER_WIDTH-1:0] recovery_event_count;

    integer passed = 0;
    integer failed = 0;

    reg [DATA_WIDTH-1:0] original_data;
    reg [DATA_WIDTH-1:0] replacement_data;

    wire [CODE_WIDTH-1:0] expected_repair_codeword;

    always #5 clk = ~clk;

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

        .repair_valid(repair_valid),
        .repair_address(repair_address),
        .repair_data(repair_data),
        .repair_accept(repair_accept),

        .repair_event_pulse(repair_event_pulse),
        .repair_rejected_pulse(repair_rejected_pulse),
        .repair_count(repair_count),
        .repair_rejected_count(repair_rejected_count),

        .write_pointer(write_pointer),
        .read_pointer(read_pointer),

        .recovery_event_pulse(recovery_event_pulse),
        .recovery_event_count(recovery_event_count)
    );

    secded_encoder #(
        .DATA_WIDTH(DATA_WIDTH),
        .CODE_WIDTH(CODE_WIDTH)
    ) reference_encoder (
        .data_in(replacement_data),
        .codeword_out(expected_repair_codeword)
    );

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

    task write_original_word;
        begin
            @(negedge clk);
            write_data = original_data;
            write_request = 1'b1;
            #1;
            check(write_accept, "Original FIFO write is accepted");

            @(posedge clk);
            #1;
            check(occupancy == 1, "FIFO occupancy becomes one");

            @(negedge clk);
            write_request = 1'b0;
        end
    endtask

    task inject_bit;
        input [5:0] bit_number;
        begin
            @(negedge clk);
            fault_inject_address = 0;
            fault_inject_bit_index = bit_number;
            fault_inject_valid = 1'b1;

            #1;
            check(fault_inject_accept,
                  "Fault injection request is accepted");

            @(posedge clk);
            #1;

            @(negedge clk);
            fault_inject_valid = 1'b0;
        end
    endtask

    initial begin

        original_data = 32'h1357_A9C3;
        replacement_data = 32'hDEAD_BEEF;

        $display("");
        $display("==================================================");
        $display(" STAGE 4 - PRODUCTION TRUSTED REPAIR TEST");
        $display("==================================================");

        // TEST 1: RESET
        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 0;

        #1;
        check(empty, "FIFO starts empty after reset");
        check(occupancy == 0, "Reset occupancy is zero");

        // TEST 2: WRITE ORIGINAL DATA
        $display("");
        $display("---- TEST 2: ORIGINAL FIFO WRITE ----");

        write_original_word();

        check(read_pointer == 0,
              "Original FIFO entry is at address zero");

        // TEST 3: INJECT TWO ERRORS
        $display("");
        $display("---- TEST 3: DOUBLE-BIT CORRUPTION ----");

        inject_bit(0);
        inject_bit(1);

        #1;
        check(decoder_uncorrectable,
              "Double-bit corruption is detected");

        check(!decoder_corrected,
              "Double-bit corruption is not falsely corrected");

        check(!read_valid,
              "Corrupted FIFO entry is not marked readable");

        // Explicitly attempt a normal read.
        @(negedge clk);
        read_request = 1'b1;
        #1;

        check(!read_accept,
              "Normal read is blocked for corrupted entry");

        @(posedge clk);
        #1;

        check(occupancy == 1,
              "Blocked read preserves FIFO occupancy");

        check(read_pointer == 0,
              "Blocked read preserves FIFO read pointer");

        @(negedge clk);
        read_request = 1'b0;

        // TEST 4: TRUSTED REPAIR THROUGH REAL PORTS
        $display("");
        $display("---- TEST 4: TRUSTED REPAIR PORT ----");

        @(negedge clk);
        repair_address = 0;
        repair_data = replacement_data;
        repair_valid = 1'b1;

        #1;
        check(repair_accept,
              "Trusted replacement is accepted through RTL port");

        @(posedge clk);
        #1;

        check(repair_event_pulse,
              "Successful repair event pulse is asserted");

        check(repair_count == 1,
              "Successful repair counter increments");

        check(repair_rejected_count == 0,
              "No repair request was rejected");

        check(recovery_event_pulse,
              "Recovery event pulse is asserted");

        check(recovery_event_count == 1,
              "Recovery event counter increments");

        check(occupancy == 1,
              "Repair does not change FIFO occupancy");

        check(read_pointer == 0,
              "Repair does not advance FIFO read pointer");

        // The memory is inspected read-only here.
        // No hierarchical memory write is performed.
        check(
            dut.protected_memory.memory[0] ===
            expected_repair_codeword,
            "Stored 39-bit codeword equals fresh SECDED encoding"
        );

        @(negedge clk);
        repair_valid = 1'b0;

        #1;
        check(!decoder_uncorrectable,
              "Repair clears uncorrectable decoder status");

        check(!decoder_corrected,
              "Repaired codeword is clean, not corrected");

        check(read_valid,
              "Repaired FIFO entry becomes readable");

        check(read_data === replacement_data,
              "Decoder presents trusted replacement data");

        // TEST 5: NORMAL FIFO READ AFTER REPAIR
        $display("");
        $display("---- TEST 5: NORMAL FIFO READBACK ----");

        @(negedge clk);
        read_request = 1'b1;
        #1;

        check(read_accept,
              "Normal FIFO read is accepted after repair");

        check(read_data === replacement_data,
              "Normal FIFO read returns replacement data");

        @(posedge clk);
        #1;

        check(occupancy == 0,
              "FIFO occupancy returns to zero");

        check(empty,
              "FIFO becomes empty after repaired read");

        @(negedge clk);
        read_request = 1'b0;

        // TEST 6: FINAL COUNTERS
        $display("");
        $display("---- TEST 6: FINAL COUNTERS ----");

        check(injected_fault_count == 2,
              "Exactly two injected faults are counted");

        check(uncorrectable_error_count == 1,
              "Blocked corrupted read is counted once");

        check(repair_count == 1,
              "Exactly one trusted repair is counted");

        check(repair_rejected_count == 0,
              "Rejected repair count remains zero");

        check(occupancy == 0 && empty,
              "Final FIFO state is empty");


        // =================================================
        // TEST 7: REJECTED REPAIR REQUESTS
        // =================================================

        $display("");
        $display("---- TEST 7: REPAIR REJECTION AND CONFLICTS ----");

        // CASE 1: Unoccupied address.
        @(negedge clk);
        repair_address = 0;
        repair_valid = 1'b1;
        #1;

        check(!repair_accept,
              "Repair to an unoccupied address is rejected");

        @(posedge clk);
        #1;

        check(repair_rejected_pulse,
              "Unoccupied-address rejection pulse is asserted");
        check(repair_rejected_count == 1,
              "Unoccupied-address rejection is counted");

        @(negedge clk);
        repair_valid = 1'b0;

        // CASE 2: Address equal to DEPTH is invalid.
        @(negedge clk);
        repair_address = DEPTH;
        repair_valid = 1'b1;
        #1;

        check(!repair_accept,
              "Repair address equal to DEPTH is rejected");

        @(posedge clk);
        #1;

        check(repair_rejected_pulse,
              "DEPTH rejection pulse is asserted");
        check(repair_rejected_count == 2,
              "DEPTH rejection is counted");

        @(negedge clk);
        repair_valid = 1'b0;

        // CASE 3: Address above DEPTH is invalid.
        @(negedge clk);
        repair_address = 15;
        repair_valid = 1'b1;
        #1;

        check(!repair_accept,
              "Repair address above DEPTH is rejected");

        @(posedge clk);
        #1;

        check(repair_rejected_pulse,
              "Out-of-range rejection pulse is asserted");
        check(repair_rejected_count == 3,
              "Out-of-range rejection is counted");

        @(negedge clk);
        repair_valid = 1'b0;

        // Refill FIFO. Address 1 becomes occupied.
        write_data = 32'h2468_ACED;
        write_request = 1'b1;
        #1;

        check(write_accept,
              "Normal write is accepted before conflict test");

        @(posedge clk);
        #1;

        check(occupancy == 1,
              "FIFO contains the new conflict-test entry");

        @(negedge clk);
        write_request = 1'b0;

        // CASE 4: Repair conflicts with a normal write.
        // The normal write may proceed; repair must not.
        @(negedge clk);
        repair_address = 0;
        repair_data = 32'hAAAA_5555;
        repair_valid = 1'b1;
        write_data = 32'h1122_3344;
        write_request = 1'b1;
        #1;

        check(!repair_accept,
              "Repair is rejected during a normal write request");

        check(write_accept,
              "Normal write remains independently accepted");

        @(posedge clk);
        #1;

        check(repair_rejected_pulse,
              "Write-conflict rejection pulse is asserted");
        check(repair_rejected_count == 4,
              "Write-conflict rejection is counted");
        check(
            dut.protected_memory.memory[0] === expected_repair_codeword,
            "Rejected write-conflict repair does not alter address zero"
        );
        check(occupancy == 2,
              "Normal write updates occupancy despite repair rejection");

        @(negedge clk);
        repair_valid = 1'b0;
        write_request = 1'b0;

        // CASE 5: Repair conflicts with a normal read.
        // The normal read may proceed; repair must not.
        @(negedge clk);
        repair_address = 0;
        repair_valid = 1'b1;
        read_request = 1'b1;
        #1;

        check(!repair_accept,
              "Repair is rejected during a normal read request");

        check(read_accept,
              "Normal read remains independently accepted");

        @(posedge clk);
        #1;

        check(repair_rejected_pulse,
              "Read-conflict rejection pulse is asserted");
        check(repair_rejected_count == 5,
              "Read-conflict rejection is counted");
        check(occupancy == 1,
              "Normal read updates occupancy despite repair rejection");

        @(negedge clk);
        repair_valid = 1'b0;
        read_request = 1'b0;

        // CASE 6: Repair conflicts with fault injection.
        // Fault injection may proceed; repair must not.
        @(negedge clk);
        repair_address = 1;
        repair_valid = 1'b1;
        fault_inject_address = 1;
        fault_inject_bit_index = 0;
        fault_inject_valid = 1'b1;
        #1;

        check(!repair_accept,
              "Repair is rejected during fault injection");

        check(fault_inject_accept,
              "Fault injection remains independently accepted");

        @(posedge clk);
        #1;

        check(repair_rejected_pulse,
              "Fault-conflict rejection pulse is asserted");
        check(repair_rejected_count == 6,
              "Fault-conflict rejection is counted");
        check(injected_fault_count == 3,
              "Accepted fault injection is counted");

        @(negedge clk);
        repair_valid = 1'b0;
        fault_inject_valid = 1'b0;

        // CASE 7: Repair request while reset is active.
        @(negedge clk);
        reset = 1'b1;
        repair_valid = 1'b1;
        repair_address = 1;
        #1;

        check(!repair_accept,
              "Repair is rejected while reset is active");

        @(posedge clk);
        #1;

        check(!repair_event_pulse,
              "No successful repair event occurs during reset");
        check(!repair_rejected_pulse,
              "Reset suppresses repair rejection event pulse");
        check(repair_count == 0,
              "Reset clears successful repair counter");
        check(repair_rejected_count == 0,
              "Reset clears rejected repair counter");
        check(occupancy == 0 && empty,
              "Reset restores empty FIFO state");

        @(negedge clk);
        repair_valid = 1'b0;
        reset = 1'b0;

        $display("[INFO] Seven repair rejection conditions exercised.");

        // =================================================

        // SUMMARY
        $display("");
        $display("==================================================");
        $display(" PRODUCTION REPAIR TEST SUMMARY");
        $display("==================================================");
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0) begin
            $display(
                "[SUCCESS] TRUSTED FIFO REPAIR INTERFACE VERIFIED"
            );
        end
        else begin
            $display(
                "[FAILURE] TRUSTED FIFO REPAIR TESTS FAILED"
            );
        end

        $display("==================================================");

        $finish;
    end

    initial begin
        #100000;
        $display("[TIMEOUT] Repair-interface test timed out");
        $finish;
    end

endmodule
