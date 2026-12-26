
`timescale 1ns/1ps

module fifo_write_controller #(
    parameter DEPTH = 256,
    parameter ADDR_WIDTH = 8
)(
    input wire clk,
    input wire reset,

    input wire write_request,
    input wire fifo_full,

    output reg [ADDR_WIDTH-1:0] write_pointer,
    output wire write_accept
);

    // Accept a write only when a request is present
    // and the FIFO is not full.
    assign write_accept = write_request && !fifo_full;

    // Update the write pointer.
    always @(posedge clk) begin

        if (reset) begin
            write_pointer <= {ADDR_WIDTH{1'b0}};
        end

        else if (write_accept) begin

            if (write_pointer == DEPTH - 1) begin
                write_pointer <= {ADDR_WIDTH{1'b0}};
            end

            else begin
                write_pointer <= write_pointer + 1'b1;
            end

        end

    end

endmodule
