
`timescale 1ns/1ps

module fifo_read_controller #(
    parameter DEPTH = 256,
    parameter ADDR_WIDTH = 8
)(
    input wire clk,
    input wire reset,

    input wire read_request,
    input wire fifo_empty,

    output reg [ADDR_WIDTH-1:0] read_pointer,
    output wire read_accept
);

    // Accept a read only when data is available.
    assign read_accept = read_request && !fifo_empty;

    // Update the read pointer.
    always @(posedge clk) begin

        if (reset) begin
            read_pointer <= {ADDR_WIDTH{1'b0}};
        end

        else if (read_accept) begin

            if (read_pointer == DEPTH - 1) begin
                read_pointer <= {ADDR_WIDTH{1'b0}};
            end

            else begin
                read_pointer <= read_pointer + 1'b1;
            end

        end

    end

endmodule
