`timescale 1ns/1ps

module stage9_ecc_exhaustive_tb;

    reg  [40:0] data_in;
    wire [47:0] encoded_codeword;

    reg  [47:0] damaged_codeword;
    wire [40:0] decoded_data;
    wire error_detected;
    wire single_error_corrected;
    wire uncorrectable_error;

    integer bit_index;
    integer second_bit_index;
    integer checks;
    integer failures;

    secded_41_encoder encoder (
        .data_in(data_in),
        .codeword_out(encoded_codeword)
    );

    secded_41_decoder decoder (
        .codeword_in(damaged_codeword),
        .data_out(decoded_data),
        .error_detected(error_detected),
        .single_error_corrected(single_error_corrected),
        .uncorrectable_error(uncorrectable_error)
    );

    task test_single_bit;
        input integer position;
        begin
            damaged_codeword = encoded_codeword ^ (48'b1 << position);
            #1;

            checks = checks + 1;

            if (
                decoded_data !== data_in ||
                error_detected !== 1'b1 ||
                single_error_corrected !== 1'b1 ||
                uncorrectable_error !== 1'b0
            ) begin
                failures = failures + 1;
                $display(
                    "[FAIL] Single-bit position %0d: data=%h error=%b corrected=%b uncorrectable=%b",
                    position,
                    decoded_data,
                    error_detected,
                    single_error_corrected,
                    uncorrectable_error
                );
            end
        end
    endtask

    task test_double_bit;
        input integer first_position;
        input integer second_position;
        begin
            damaged_codeword =
                encoded_codeword ^
                (48'b1 << first_position) ^
                (48'b1 << second_position);

            #1;

            checks = checks + 1;

            if (
                error_detected !== 1'b1 ||
                single_error_corrected !== 1'b0 ||
                uncorrectable_error !== 1'b1 ||
                decoded_data !== 41'b0
            ) begin
                failures = failures + 1;
                $display(
                    "[FAIL] Double-bit positions %0d,%0d: data=%h error=%b corrected=%b uncorrectable=%b",
                    first_position,
                    second_position,
                    decoded_data,
                    error_detected,
                    single_error_corrected,
                    uncorrectable_error
                );
            end
        end
    endtask

    initial begin
        checks = 0;
        failures = 0;

        data_in = 41'h1A5C39D2E71;
        damaged_codeword = 48'b0;

        #1;

        $display("");
        $display("==============================================");
        $display(" STAGE 9 EXHAUSTIVE SECDED VERIFICATION");
        $display("==============================================");

        // Baseline: no corruption.
        damaged_codeword = encoded_codeword;
        #1;

        checks = checks + 1;

        if (
            decoded_data !== data_in ||
            error_detected !== 1'b0 ||
            single_error_corrected !== 1'b0 ||
            uncorrectable_error !== 1'b0
        ) begin
            failures = failures + 1;
            $display("[FAIL] Clean codeword baseline.");
        end
        else begin
            $display("[PASS] Clean codeword baseline.");
        end

        // All 48 possible single-bit error positions.
        $display("");
        $display("[STAGE9] Testing all 48 single-bit positions.");

        for (bit_index = 0; bit_index < 48;
             bit_index = bit_index + 1) begin
            test_single_bit(bit_index);
        end

        // Every unique pair among the 48 codeword bits.
        $display("");
        $display("[STAGE9] Testing all 1128 double-bit pairs.");

        for (bit_index = 0; bit_index < 48;
             bit_index = bit_index + 1) begin

            for (second_bit_index = bit_index + 1;
                 second_bit_index < 48;
                 second_bit_index = second_bit_index + 1) begin

                test_double_bit(bit_index, second_bit_index);

            end
        end

        $display("");
        $display("==============================================");
        $display(" STAGE 9 ECC EXHAUSTIVE RESULTS");
        $display(" Total checks : %0d", checks);
        $display(" Failed checks: %0d", failures);
        $display(" Single-bit cases: 48");
        $display(" Double-bit cases: 1128");
        $display("==============================================");

        if (failures == 0 && checks == 1177) begin
            $display("[SUCCESS] STAGE 9 EXHAUSTIVE ECC TESTS PASSED.");
            $finish;
        end
        else begin
            $display("[FAILURE] STAGE 9 EXHAUSTIVE ECC TESTS FAILED.");
            $fatal(1, "ECC exhaustive verification failed.");
        end
    end

endmodule