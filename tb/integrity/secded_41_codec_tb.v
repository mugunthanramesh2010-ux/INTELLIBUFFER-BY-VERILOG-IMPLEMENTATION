`timescale 1ns/1ps

module secded_41_codec_tb;

    reg  [40:0] data_in;
    reg  [47:0] codeword_in;

    wire [47:0] encoded_word;
    wire [40:0] decoded_data;

    wire error_detected;
    wire single_error_corrected;
    wire uncorrectable_error;

    integer passed;
    integer failed;

    integer pattern;
    integer bit_index;
    integer bit_a;
    integer bit_b;

    reg [40:0] test_data;
    reg [47:0] corrupted_word;

    // -------------------------------------------------
    // ENCODER
    // -------------------------------------------------

    secded_41_encoder encoder (
        .data_in(data_in),
        .codeword_out(encoded_word)
    );

    // -------------------------------------------------
    // DECODER
    // -------------------------------------------------

    secded_41_decoder decoder (
        .codeword_in(codeword_in),
        .data_out(decoded_data),
        .error_detected(error_detected),
        .single_error_corrected(single_error_corrected),
        .uncorrectable_error(uncorrectable_error)
    );

    // -------------------------------------------------
    // DATA PATTERN GENERATOR
    // -------------------------------------------------

    function [40:0] make_pattern;

        input integer seed;

        integer i;

        begin
            for (i = 0; i < 41; i = i + 1) begin
                make_pattern[i] =
                    ((seed + (i * 3)) % 7) < 3;
            end
        end

    endfunction

    // -------------------------------------------------
    // CLEAN CODEWORD TEST
    // -------------------------------------------------

    task check_clean;

        input [40:0] expected_data;

        begin

            data_in = expected_data;
            #1;

            codeword_in = encoded_word;
            #1;

            if (
                decoded_data === expected_data &&
                error_detected === 1'b0 &&
                single_error_corrected === 1'b0 &&
                uncorrectable_error === 1'b0
            ) begin
                passed = passed + 1;
            end
            else begin
                failed = failed + 1;

                $display(
                    "[FAIL] Clean test expected=%h actual=%h",
                    expected_data,
                    decoded_data
                );
            end

        end

    endtask

    // -------------------------------------------------
    // SINGLE-BIT ERROR TEST
    // -------------------------------------------------

    task check_single_error;

        input [40:0] expected_data;
        input integer error_position;

        begin

            data_in = expected_data;
            #1;

            corrupted_word = encoded_word;

            corrupted_word[error_position] =
                ~corrupted_word[error_position];

            codeword_in = corrupted_word;
            #1;

            if (
                decoded_data === expected_data &&
                error_detected === 1'b1 &&
                single_error_corrected === 1'b1 &&
                uncorrectable_error === 1'b0
            ) begin
                passed = passed + 1;
            end
            else begin
                failed = failed + 1;

                $display(
                    "[FAIL] Single-bit error at bit %0d",
                    error_position
                );

                $display(
                    "Expected=%h Actual=%h",
                    expected_data,
                    decoded_data
                );
            end

        end

    endtask

    // -------------------------------------------------
    // DOUBLE-BIT ERROR TEST
    // -------------------------------------------------

    task check_double_error;

        input [40:0] expected_data;
        input integer first_position;
        input integer second_position;

        begin

            data_in = expected_data;
            #1;

            corrupted_word = encoded_word;

            corrupted_word[first_position] =
                ~corrupted_word[first_position];

            corrupted_word[second_position] =
                ~corrupted_word[second_position];

            codeword_in = corrupted_word;
            #1;

            if (
                error_detected === 1'b1 &&
                single_error_corrected === 1'b0 &&
                uncorrectable_error === 1'b1 &&
                decoded_data === 41'b0
            ) begin
                passed = passed + 1;
            end
            else begin
                failed = failed + 1;

                $display(
                    "[FAIL] Double-bit error at bits %0d and %0d",
                    first_position,
                    second_position
                );
            end

        end

    endtask

    // -------------------------------------------------
    // MAIN TEST SEQUENCE
    // -------------------------------------------------

    initial begin

        passed = 0;
        failed = 0;

        data_in = 41'b0;
        codeword_in = 48'b0;

        test_data = 41'b0;
        corrupted_word = 48'b0;

        $display("");
        $display("========================================");
        $display(" STAGE 6 - 41-BIT SECDED VERIFICATION");
        $display("========================================");

        // TEST 1: CLEAN DATA

        $display("");
        $display("TEST 1: CLEAN ENCODING AND DECODING");

        for (pattern = 0; pattern < 32;
             pattern = pattern + 1) begin

            test_data = make_pattern(pattern);

            check_clean(test_data);

        end

        // TEST 2: ALL SINGLE-BIT ERRORS

        $display("");
        $display("TEST 2: SINGLE-BIT ERROR CORRECTION");

        for (pattern = 0; pattern < 32;
             pattern = pattern + 1) begin

            test_data = make_pattern(pattern);

            for (bit_index = 0; bit_index < 48;
                 bit_index = bit_index + 1) begin

                check_single_error(
                    test_data,
                    bit_index
                );

            end

        end

        // TEST 3: ALL DOUBLE-BIT COMBINATIONS

        $display("");
        $display("TEST 3: DOUBLE-BIT ERROR DETECTION");

        test_data = make_pattern(100);

        for (bit_a = 0; bit_a < 48;
             bit_a = bit_a + 1) begin

            for (bit_b = bit_a + 1; bit_b < 48;
                 bit_b = bit_b + 1) begin

                check_double_error(
                    test_data,
                    bit_a,
                    bit_b
                );

            end

        end

        // FINAL REPORT

        $display("");
        $display("========================================");
        $display(" STAGE 6 CODEC TEST RESULTS");
        $display("========================================");

        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0) begin

            $display("");
            $display("[SUCCESS] ALL 41-BIT SECDED TESTS PASSED");

        end
        else begin

            $display("");
            $display("[FAILURE] SECDED VERIFICATION FAILED");

        end

        $display("========================================");

        $finish;

    end

endmodule
