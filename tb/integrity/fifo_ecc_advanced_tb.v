`timescale 1ns/1ps

module fifo_ecc_advanced_tb;

    localparam DATA_WIDTH = 32;
    localparam DEPTH = 10;
    localparam ADDR_WIDTH = 4;
    localparam OCC_WIDTH = 5;
    localparam CODE_WIDTH = 39;

    reg clk;
    reg reset;

    reg write_request;
    reg [DATA_WIDTH-1:0] write_data;
    wire write_accept;

    reg read_request;
    wire read_valid;
    wire [DATA_WIDTH-1:0] read_data;
    wire read_accept;

    reg [OCC_WIDTH-1:0] almost_full_threshold;
    reg [OCC_WIDTH-1:0] almost_empty_threshold;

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

    wire [31:0] corrected_error_count;
    wire [31:0] uncorrectable_error_count;

    reg fault_inject_valid;
    reg [ADDR_WIDTH-1:0] fault_inject_address;
    reg [5:0] fault_inject_bit_index;
    wire fault_inject_accept;
    wire [31:0] injected_fault_count;

    wire [ADDR_WIDTH-1:0] write_pointer;
    wire [ADDR_WIDTH-1:0] read_pointer;

    wire recovery_event_pulse;
    wire [31:0] recovery_event_count;

    reg [31:0] trusted_data;
    wire [38:0] trusted_codeword;

    reg [31:0] full_test_data [0:DEPTH-1];

    reg [ADDR_WIDTH-1:0] target_address;
    reg [31:0] saved_injected_count;

    integer passed;
    integer failed;
    integer bit_index;
    integer pair_index;
    integer i;

    reg [5:0] pair_first [0:5];
    reg [5:0] pair_second [0:5];

    fifo_ecc_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .OCC_WIDTH(OCC_WIDTH),
        .CODE_WIDTH(CODE_WIDTH),
        .COUNTER_WIDTH(32)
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

    secded_encoder recovery_encoder (
        .data_in(trusted_data),
        .codeword_out(trusted_codeword)
    );

    always #5 clk = ~clk;

    task automatic check;
        input condition;
        input string message;
        begin
            if (condition === 1'b1) begin
                passed = passed + 1;
                $display("[PASS] %s", message);
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] %s", message);
            end
        end
    endtask

    task automatic write_word;
        input [31:0] value;
        begin
            @(negedge clk);
            write_data = value;
            write_request = 1'b1;

            #1;
            check(write_accept === 1'b1,
                  "FIFO accepts requested write");

            @(posedge clk);
            @(negedge clk);
            write_request = 1'b0;
        end
    endtask

    task automatic read_expected;
        input [31:0] expected_value;
        reg valid_sample;
        reg [31:0] data_sample;
        begin
            @(negedge clk);
            read_request = 1'b1;

            #1;
            valid_sample = read_valid;
            data_sample = read_data;

            check(valid_sample === 1'b1,
                  "FIFO presents a valid readable word");

            check(data_sample === expected_value,
                  "FIFO returns the expected data");

            @(posedge clk);
            @(negedge clk);
            read_request = 1'b0;
        end
    endtask

    task automatic inject_bit;
        input [ADDR_WIDTH-1:0] address_value;
        input [5:0] bit_value;
        begin
            @(negedge clk);
            fault_inject_address = address_value;
            fault_inject_bit_index = bit_value;
            fault_inject_valid = 1'b1;

            #1;
            check(fault_inject_accept === 1'b1,
                  "Valid fault injection is accepted");

            @(posedge clk);
            @(negedge clk);
            fault_inject_valid = 1'b0;
        end
    endtask

    task automatic inject_invalid;
        input [ADDR_WIDTH-1:0] address_value;
        input [5:0] bit_value;
        input string description;
        begin
            @(negedge clk);
            fault_inject_address = address_value;
            fault_inject_bit_index = bit_value;
            fault_inject_valid = 1'b1;

            #1;
            check(fault_inject_accept === 1'b0,
                  description);

            @(posedge clk);
            @(negedge clk);
            fault_inject_valid = 1'b0;
        end
    endtask

    task automatic blocked_read;
        begin
            @(negedge clk);
            read_request = 1'b1;

            #1;
            check(read_valid === 1'b0,
                  "Uncorrectable word is not marked readable");

            check(read_accept === 1'b0,
                  "Uncorrectable word is not accepted by read path");

            @(posedge clk);
            @(negedge clk);
            read_request = 1'b0;
        end
    endtask

    task automatic trusted_repair;
        input [ADDR_WIDTH-1:0] address_value;
        input [31:0] replacement_data;
        begin
            @(negedge clk);

            trusted_data = replacement_data;
            #1;

            // Testbench-only trusted recovery operation.
            // This is NOT a repair port in the production RTL.
            dut.protected_memory.memory[address_value] =
                trusted_codeword;

            #1;
            check(decoder_uncorrectable === 1'b0,
                  "Trusted replacement removes uncorrectable ECC status");

            check(decoder_corrected === 1'b0,
                  "Trusted replacement is a clean codeword");
        end
    endtask

    initial begin

        clk = 1'b0;
        reset = 1'b1;

        write_request = 1'b0;
        write_data = 32'b0;

        read_request = 1'b0;

        almost_full_threshold = 5'd8;
        almost_empty_threshold = 5'd2;

        fault_inject_valid = 1'b0;
        fault_inject_address = 4'b0;
        fault_inject_bit_index = 6'b0;

        trusted_data = 32'b0;

        passed = 0;
        failed = 0;

        pair_first[0] = 0;  pair_second[0] = 1;
        pair_first[1] = 2;  pair_second[1] = 17;
        pair_first[2] = 5;  pair_second[2] = 32;
        pair_first[3] = 7;  pair_second[3] = 38;
        pair_first[4] = 16; pair_second[4] = 37;
        pair_first[5] = 31; pair_second[5] = 38;

        $display("");
        $display("==================================================");
        $display(" INTELLIBUFFER ADVANCED ECC FIFO VERIFICATION");
        $display("==================================================");
        $display("FIFO depth       : %0d", DEPTH);
        $display("Data width       : %0d", DATA_WIDTH);
        $display("ECC codeword     : %0d bits", CODE_WIDTH);
        $display("Single-bit tests : 39");
        $display("Double-bit cases : 6");
        $display("");

        repeat (3) @(posedge clk);
        @(negedge clk);
        reset = 1'b0;

        #1;
        check(empty === 1'b1,
              "Reset initializes FIFO as empty");

        check(occupancy == 0,
              "Reset initializes occupancy to zero");

        check(write_pointer == 0 && read_pointer == 0,
              "Reset initializes both FIFO pointers");

        // --------------------------------------------------
        // TEST 1: ALL 39 SINGLE-BIT POSITIONS
        // --------------------------------------------------

        $display("");
        $display("---- TEST 1: ALL 39 SINGLE-BIT POSITIONS ----");

        for (bit_index = 0; bit_index < CODE_WIDTH;
             bit_index = bit_index + 1) begin

            write_word(32'hA5000000 ^ bit_index);

            target_address = read_pointer;

            inject_bit(target_address, bit_index[5:0]);

            #1;
            check(decoder_corrected === 1'b1,
                  "Single-bit error is identified as correctable");

            check(decoder_uncorrectable === 1'b0,
                  "Single-bit error is not classified as uncorrectable");

            read_expected(32'hA5000000 ^ bit_index);

            if (bit_index == 38) begin
                check(corrected_error_count == 39,
                      "Overall parity bit 38 is corrected through FIFO read");
            end
        end

        check(corrected_error_count == 39,
              "All 39 single-bit errors were corrected");

        check(empty === 1'b1,
              "FIFO is empty after all single-bit transactions");

        // --------------------------------------------------
        // TEST 2: DOUBLE-BIT ERROR COMBINATIONS
        // --------------------------------------------------

        $display("");
        $display("---- TEST 2: DOUBLE-BIT ERROR COMBINATIONS ----");

        for (pair_index = 0; pair_index < 6;
             pair_index = pair_index + 1) begin

            trusted_data = 32'hD2000000 + pair_index;

            write_word(trusted_data);

            target_address = read_pointer;

            inject_bit(target_address, pair_first[pair_index]);
            inject_bit(target_address, pair_second[pair_index]);

            #1;
            check(decoder_uncorrectable === 1'b1,
                  "Two-bit corruption is detected as uncorrectable");

            check(decoder_corrected === 1'b0,
                  "Double-bit corruption is not falsely corrected");

            blocked_read();

            check(occupancy == 1,
                  "Blocked double-error read preserves occupancy");

            check(read_pointer == target_address,
                  "Blocked double-error read preserves read pointer");

            trusted_repair(target_address,
                           32'hD2000000 + pair_index);

            read_expected(32'hD2000000 + pair_index);

            check(empty === 1'b1,
                  "FIFO empties after trusted recovery and retry");
        end

        check(uncorrectable_error_count == 6,
              "Six double-bit read attempts are counted");

        // --------------------------------------------------
        // TEST 3: INVALID FAULT INJECTION REQUESTS
        // --------------------------------------------------

        $display("");
        $display("---- TEST 3: INVALID FAULT INJECTION ----");

        saved_injected_count = injected_fault_count;

        // DEPTH=10, so addresses 10 through 15 are invalid.
        inject_invalid(4'd10, 6'd0,
                       "Address equal to FIFO depth is rejected");

        inject_invalid(4'd15, 6'd0,
                       "Largest representable invalid address is rejected");

        // Codeword bits are 0 through 38.
        inject_invalid(4'd0, 6'd39,
                       "Bit index 39 is rejected");

        inject_invalid(4'd0, 6'd63,
                       "Maximum six-bit index is rejected");

        check(injected_fault_count == saved_injected_count,
              "Invalid injection requests do not increment fault counter");

        check(empty === 1'b1,
              "Invalid injection tests do not create FIFO entries");

        // --------------------------------------------------
        // TEST 4: POINTER WRAP-AROUND
        // --------------------------------------------------

        $display("");
        $display("---- TEST 4: POINTER WRAP-AROUND ----");

        check(write_pointer == 5 && read_pointer == 5,
              "Pointers wrapped correctly after 45 FIFO transactions");

        // --------------------------------------------------
        // TEST 5: FULL, OVERFLOW, EMPTY AND UNDERFLOW
        // --------------------------------------------------

        $display("");
        $display("---- TEST 5: FULL / EMPTY / OVERFLOW / UNDERFLOW ----");

        for (i = 0; i < DEPTH; i = i + 1) begin
            full_test_data[i] = 32'hF1000000 + i;
            write_word(full_test_data[i]);
        end

        #1;
        check(full === 1'b1,
              "FIFO asserts full at exact configured depth");

        check(occupancy == DEPTH,
              "FIFO occupancy reaches configured depth");

        // Attempt one additional write while full.
        @(negedge clk);
        write_data = 32'hFFFFFFFF;
        write_request = 1'b1;

        #1;
        check(write_accept === 1'b0,
              "FIFO rejects a write while full");

        @(posedge clk);
        @(negedge clk);
        write_request = 1'b0;

        check(occupancy == DEPTH,
              "Rejected full-FIFO write does not change occupancy");

        for (i = 0; i < DEPTH; i = i + 1) begin
            read_expected(full_test_data[i]);
        end

        #1;
        check(empty === 1'b1,
              "FIFO asserts empty after final read");

        check(occupancy == 0,
              "FIFO occupancy returns to zero");

        // Attempt one read while empty.
        @(negedge clk);
        read_request = 1'b1;

        #1;
        check(read_valid === 1'b0,
              "FIFO does not present valid data while empty");

        check(read_accept === 1'b0,
              "FIFO rejects a read while empty");

        @(posedge clk);
        @(negedge clk);
        read_request = 1'b0;

        check(occupancy == 0,
              "Rejected empty-FIFO read does not change occupancy");

        check(write_pointer == 5 && read_pointer == 5,
              "Pointers remain correctly wrapped after full and empty test");

        // --------------------------------------------------
        // TEST 6: FINAL COUNTER AND INTEGRITY CHECKS
        // --------------------------------------------------

        $display("");
        $display("---- TEST 6: FINAL ECC COUNTERS ----");

        check(corrected_error_count == 39,
              "Final corrected-error count equals 39");

        check(uncorrectable_error_count == 6,
              "Final uncorrectable-error count equals 6");

        check(injected_fault_count == 51,
              "Final accepted injected-fault count equals 51");

        check(empty === 1'b1 && occupancy == 0,
              "Final FIFO state is empty with zero occupancy");

        $display("");
        $display("==================================================");
        $display(" ADVANCED ECC FIFO TEST SUMMARY");
        $display("==================================================");
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0) begin
            $display("[SUCCESS] ALL ADVANCED ECC FIFO TESTS PASSED");
        end
        else begin
            $display("[FAILURE] ADVANCED ECC FIFO TESTS FAILED");
        end

        $display("==================================================");

        $finish;
    end

endmodule
