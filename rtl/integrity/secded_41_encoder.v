`timescale 1ns/1ps

module secded_41_encoder (
    input  wire [40:0] data_in,
    output reg  [47:0] codeword_out
);

    integer position;
    integer data_index;
    integer parity_index;
    integer parity_position;

    always @(*) begin

        // Initialize the complete codeword.
        codeword_out = 48'b0;

        data_index = 0;

        // -------------------------------------------------
        // PLACE 41 DATA BITS IN NON-PARITY POSITIONS
        // -------------------------------------------------

        for (position = 1; position <= 47; position = position + 1) begin

            if (
                (position != 1)  &&
                (position != 2)  &&
                (position != 4)  &&
                (position != 8)  &&
                (position != 16) &&
                (position != 32)
            ) begin

                codeword_out[position - 1] = data_in[data_index];

                data_index = data_index + 1;

            end

        end

        // -------------------------------------------------
        // GENERATE SIX HAMMING PARITY BITS
        // -------------------------------------------------

        for (parity_index = 0; parity_index < 6;
             parity_index = parity_index + 1) begin

            parity_position = 1 << parity_index;

            codeword_out[parity_position - 1] = 1'b0;

            for (position = 1; position <= 47;
                 position = position + 1) begin

                if (
                    (position & parity_position) != 0 &&
                    position != parity_position
                ) begin

                    codeword_out[parity_position - 1] =
                        codeword_out[parity_position - 1] ^
                        codeword_out[position - 1];

                end

            end

        end

        // -------------------------------------------------
        // GENERATE OVERALL EVEN PARITY
        // -------------------------------------------------

        // Bits 0 through 46 contain the Hamming code.
        // Bit 47 is the overall parity bit.

        codeword_out[47] = ^codeword_out[46:0];

    end

endmodule
