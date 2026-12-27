`timescale 1ns/1ps

module secded_41_decoder (

    input  wire [47:0] codeword_in,

    output reg  [40:0] data_out,

    output reg         error_detected,
    output reg         single_error_corrected,
    output reg         uncorrectable_error

);

    integer position;
    integer data_index;
    integer parity_index;
    integer parity_position;

    reg [5:0] syndrome;
    reg       overall_parity;

    reg [47:0] corrected_codeword;

    always @(*) begin

        // -------------------------------------------------
        // INITIALIZE
        // -------------------------------------------------

        syndrome              = 6'b0;
        overall_parity        = 1'b0;

        corrected_codeword    = codeword_in;

        data_out              = 41'b0;

        error_detected        = 1'b0;
        single_error_corrected = 1'b0;
        uncorrectable_error   = 1'b0;

        // -------------------------------------------------
        // CALCULATE SIX-BIT SYNDROME
        // -------------------------------------------------

        for (parity_index = 0; parity_index < 6;
             parity_index = parity_index + 1) begin

            parity_position = 1 << parity_index;

            for (position = 1; position <= 47;
                 position = position + 1) begin

                if ((position & parity_position) != 0) begin

                    syndrome[parity_index] =
                        syndrome[parity_index] ^
                        codeword_in[position - 1];

                end

            end

        end

        // -------------------------------------------------
        // CALCULATE OVERALL PARITY
        // -------------------------------------------------

        overall_parity = ^codeword_in;

        // -------------------------------------------------
        // SECDED ERROR CLASSIFICATION
        // -------------------------------------------------

        if (syndrome == 6'b0 && overall_parity == 1'b0) begin

            // No error.

        end

        else if (syndrome == 6'b0 && overall_parity == 1'b1) begin

            // Error in overall parity bit.

            corrected_codeword[47] =
                ~corrected_codeword[47];

            error_detected = 1'b1;

            single_error_corrected = 1'b1;

        end

        else if (syndrome != 6'b0 && overall_parity == 1'b1) begin

            // Single-bit error in Hamming code,
            // provided the syndrome identifies a valid position.

            if (syndrome <= 47) begin

                corrected_codeword[syndrome - 1] =
                    ~corrected_codeword[syndrome - 1];

                error_detected = 1'b1;

                single_error_corrected = 1'b1;

            end

            else begin

                // Invalid syndrome: do not attempt correction.

                error_detected = 1'b1;

                uncorrectable_error = 1'b1;

            end

        end

        else begin

            // Non-zero syndrome with even overall parity:
            // double-bit error is detected but not corrected.

            error_detected = 1'b1;

            uncorrectable_error = 1'b1;

        end

        // -------------------------------------------------
        // EXTRACT ORIGINAL 41 DATA BITS
        // -------------------------------------------------

        // Never present data from an uncorrectable word.

        if (!uncorrectable_error) begin

            data_index = 0;

            for (position = 1; position <= 47;
                 position = position + 1) begin

                if (
                    (position != 1)  &&
                    (position != 2)  &&
                    (position != 4)  &&
                    (position != 8)  &&
                    (position != 16) &&
                    (position != 32)
                ) begin

                    data_out[data_index] =
                        corrected_codeword[position - 1];

                    data_index = data_index + 1;

                end

            end

        end

    end

endmodule
