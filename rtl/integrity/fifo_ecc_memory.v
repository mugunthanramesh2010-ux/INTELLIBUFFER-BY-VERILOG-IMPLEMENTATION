`timescale 1ns/1ps

module fifo_ecc_memory #(
    parameter DEPTH = 256,
    parameter ADDR_WIDTH = 8,
    parameter CODE_WIDTH = 39
)(
    input wire clk,

    // Normal FIFO write
    input wire write_enable,
    input wire [ADDR_WIDTH-1:0] write_address,
    input wire [CODE_WIDTH-1:0] write_codeword,

    // FIFO read
    input wire [ADDR_WIDTH-1:0] read_address,
    output wire [CODE_WIDTH-1:0] read_codeword,

    // Controlled fault injection
    input wire fault_inject_enable,
    input wire [ADDR_WIDTH-1:0] fault_inject_address,
    input wire [5:0] fault_inject_bit_index
);

    reg [CODE_WIDTH-1:0] memory [0:DEPTH-1];

    // Synchronous memory modification.
    // Fault injection has priority over normal write.
    always @(posedge clk) begin

        if (fault_inject_enable &&
            (fault_inject_address < DEPTH) &&
            (fault_inject_bit_index < CODE_WIDTH)) begin

            memory[fault_inject_address]
                [fault_inject_bit_index] <=
                ~memory[fault_inject_address]
                  [fault_inject_bit_index];

        end

        else if (write_enable &&
                 (write_address < DEPTH)) begin

            memory[write_address] <= write_codeword;

        end

    end

    // Asynchronous read of the selected codeword.
    assign read_codeword =
        (read_address < DEPTH)
        ? memory[read_address]
        : {CODE_WIDTH{1'b0}};

endmodule
