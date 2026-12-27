`timescale 1ns/1ps

module secded_decoder #(
    parameter DATA_WIDTH = 32,
    parameter CODE_WIDTH = 39
)(
    input  wire [CODE_WIDTH-1:0] codeword_in,

    output reg  [DATA_WIDTH-1:0] data_out,

    output reg corrected,
    output reg uncorrectable,

    output reg [5:0] syndrome
);

    integer position;
    integer parity_index;
    integer data_index;

    reg [CODE_WIDTH-1:0] corrected_codeword;

    reg parity_value;
    reg overall_parity_error;

    always @(*) begin

        corrected_codeword = codeword_in;

        syndrome = 6'b000000;

        corrected = 1'b0;
        uncorrectable = 1'b0;

        parity_value = 1'b0;
        overall_parity_error = ^codeword_in;

        // Recalculate the six Hamming parity checks.

        for (parity_index = 0;
             parity_index < 6;
             parity_index = parity_index + 1) begin

            parity_value = 1'b0;

            for (position = 1; position <= 38;
                 position = position + 1) begin

                if ((position & (1 << parity_index)) != 0) begin

                    parity_value =
                        parity_value ^ codeword_in[position-1];

                end

            end

            syndrome[parity_index] = parity_value;

        end

        // SECDED decision logic.

        if ((syndrome == 6'b000000) &&
            (overall_parity_error == 1'b0)) begin

            // No detected error.

            corrected = 1'b0;
            uncorrectable = 1'b0;

        end

        else if ((syndrome == 6'b000000) &&
                 (overall_parity_error == 1'b1)) begin

            // Error in the overall parity bit.

            corrected_codeword[38] = ~codeword_in[38];

            corrected = 1'b1;
            uncorrectable = 1'b0;

        end

        else if ((syndrome != 6'b000000) &&
                 (overall_parity_error == 1'b1)) begin

            // Single-bit error in the Hamming codeword.

            if (syndrome <= 38) begin

                corrected_codeword[syndrome-1] =
                    ~codeword_in[syndrome-1];

                corrected = 1'b1;
                uncorrectable = 1'b0;

            end
            else begin

                // Syndrome points outside the valid codeword.

                corrected = 1'b0;
                uncorrectable = 1'b1;

            end

        end

        else begin

            // Nonzero syndrome with even overall parity:
            // detected double-bit error.

            corrected = 1'b0;
            uncorrectable = 1'b1;

        end

        // Never release data when an uncorrectable error is detected.

        if (uncorrectable) begin

            data_out = {DATA_WIDTH{1'b0}};

        end

        else begin

            data_out = {DATA_WIDTH{1'b0}};
            data_index = 0;

            // Extract the corrected 32-bit data.

            for (position = 1; position <= 38;
                 position = position + 1) begin

                if ((position != 1)  &&
                    (position != 2)  &&
                    (position != 4)  &&
                    (position != 8)  &&
                    (position != 16) &&
                    (position != 32)) begin

                    data_out[data_index] =
                        corrected_codeword[position-1];

                    data_index = data_index + 1;

                end

            end

        end

    end

endmodule
