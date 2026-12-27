`timescale 1ns/1ps

module secded_codec_tb;

    reg [31:0] data_in;

    wire [38:0] encoded_codeword;

    reg [38:0] faulted_codeword;

    wire [31:0] decoded_data;

    wire corrected;
    wire uncorrectable;

    wire [5:0] syndrome;

    integer passed;
    integer failed;

    integer i;
    integer j;

    // ------------------------------------------------
    // ENCODER
    // ------------------------------------------------

    secded_encoder encoder (
        .data_in(data_in),
        .codeword_out(encoded_codeword)
    );

    // ------------------------------------------------
    // DECODER
    // ------------------------------------------------

    secded_decoder decoder (
        .codeword_in(faulted_codeword),
        .data_out(decoded_data),
        .corrected(corrected),
        .uncorrectable(uncorrectable),
        .syndrome(syndrome)
    );

    // ------------------------------------------------
    // CHECK TASK
    // ------------------------------------------------

    task check;

        input condition;
        input [8*120-1:0] message;

        begin

            if (condition === 1'b1) begin
                passed = passed + 1;
            end

            else begin

                failed = failed + 1;

                $display("[FAIL] %0s", message);

            end

        end

    endtask

    // ------------------------------------------------
    // MAIN TEST
    // ------------------------------------------------

    initial begin

        passed = 0;
        failed = 0;

        data_in = 32'hA5C3_69F0;

        faulted_codeword = 39'b0;

        $display("========================================");
        $display(" INTELLIBUFFER SECDED ECC VERIFICATION");
        $display("========================================");

        // --------------------------------------------
        // TEST 1: CLEAN DATA
        // --------------------------------------------

        #5;

        faulted_codeword = encoded_codeword;

        #5;

        check(
            decoded_data === data_in,
            "Clean data is decoded correctly"
        );

        check(
            corrected == 0 && uncorrectable == 0,
            "Clean codeword reports no error"
        );

        // --------------------------------------------
        // TEST 2: SINGLE-BIT ERROR IN ALL 39 POSITIONS
        // --------------------------------------------

        for (i = 0; i < 39; i = i + 1) begin

            faulted_codeword = encoded_codeword;

            faulted_codeword[i] = ~faulted_codeword[i];

            #2;

            check(
                decoded_data === data_in &&
                corrected == 1 &&
                uncorrectable == 0,
                "Single-bit error is corrected"
            );

        end

        // --------------------------------------------
        // TEST 3: ALL POSSIBLE DOUBLE-BIT ERRORS
        // --------------------------------------------

        for (i = 0; i < 39; i = i + 1) begin

            for (j = i + 1; j < 39; j = j + 1) begin

                faulted_codeword = encoded_codeword;

                faulted_codeword[i] = ~faulted_codeword[i];

                faulted_codeword[j] = ~faulted_codeword[j];

                #2;

                check(
                    uncorrectable == 1 &&
                    corrected == 0 &&
                    decoded_data === 32'b0,
                    "Double-bit error is detected and data is blocked"
                );

            end

        end

        // --------------------------------------------
        // TEST 4: DIFFERENT DATA PATTERNS
        // --------------------------------------------

        data_in = 32'h0000_0000;

        #5;

        faulted_codeword = encoded_codeword;

        #2;

        check(
            decoded_data === data_in &&
            !corrected &&
            !uncorrectable,
            "All-zero data encodes and decodes correctly"
        );

        data_in = 32'hFFFF_FFFF;

        #5;

        faulted_codeword = encoded_codeword;

        #2;

        check(
            decoded_data === data_in &&
            !corrected &&
            !uncorrectable,
            "All-one data encodes and decodes correctly"
        );

        data_in = 32'h5555_AAAA;

        #5;

        faulted_codeword = encoded_codeword;

        #2;

        check(
            decoded_data === data_in &&
            !corrected &&
            !uncorrectable,
            "Alternating data pattern decodes correctly"
        );

        data_in = 32'h1234_5678;

        #5;

        faulted_codeword = encoded_codeword;

        #2;

        check(
            decoded_data === data_in &&
            !corrected &&
            !uncorrectable,
            "Arbitrary data pattern decodes correctly"
        );

        // --------------------------------------------
        // FINAL REPORT
        // --------------------------------------------

        $display("");
        $display("========================================");
        $display(" SECDED ECC TEST SUMMARY");
        $display("========================================");

        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0)
            $display("[SUCCESS] ALL SECDED TESTS PASSED");

        else
            $display("[FAILURE] SECDED TESTS FAILED");

        $display("========================================");

        $finish;

    end

    // ------------------------------------------------
    // SIMULATION TIMEOUT
    // ------------------------------------------------

    initial begin

        #10000;

        $display("[TIMEOUT] SECDED simulation timeout");

        $finish;

    end

endmodule