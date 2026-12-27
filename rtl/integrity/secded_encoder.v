`timescale 1ns/1ps

module secded_encoder #(
    parameter DATA_WIDTH = 32,
    parameter CODE_WIDTH = 39
)(
    input  wire [DATA_WIDTH-1:0] data_in,
    output reg  [CODE_WIDTH-1:0] codeword_out
);

    integer position;
    integer data_index;
    integer parity_index;

    reg [CODE_WIDTH-1:0] temporary_codeword;
    reg parity_value;

    always @(*) begin

        temporary_codeword = {CODE_WIDTH{1'b0}};
        data_index = 0;
        parity_value = 1'b0;

        // Place the 32 data bits into non-parity positions.
        // Hamming parity positions: 1, 2, 4, 8, 16, 32.

        for (position = 1; position <= 38; position = position + 1) begin

            if ((position != 1)  &&
                (position != 2)  &&
                (position != 4)  &&
                (position != 8)  &&
                (position != 16) &&
                (position != 32)) begin

                temporary_codeword[position-1] =
                    data_in[data_index];

                data_index = data_index + 1;

            end

        end

        // Calculate six even-parity Hamming bits.

        for (parity_index = 0;
             parity_index < 6;
             parity_index = parity_index + 1) begin

            parity_value = 1'b0;

            for (position = 1; position <= 38;
                 position = position + 1) begin

                if ((position & (1 << parity_index)) != 0) begin

                    parity_value =
                        parity_value ^ temporary_codeword[position-1];

                end

            end

            temporary_codeword[(1 << parity_index)-1] =
                parity_value;

        end

        // Overall even parity bit at position 39.

        temporary_codeword[38] = ^temporary_codeword[37:0];

        codeword_out = temporary_codeword;

    end

endmodule
