
`timescale 1ns/1ps

module fifo_occupancy #(
    parameter DEPTH = 256,
    parameter ADDR_WIDTH = 8,
    parameter OCC_WIDTH = ADDR_WIDTH + 1
)(
    input wire clk,
    input wire reset,

    input wire write_accept,
    input wire read_accept,

    output reg [OCC_WIDTH-1:0] occupancy
);

    always @(posedge clk) begin

        if (reset) begin
            occupancy <= {OCC_WIDTH{1'b0}};
        end

        else begin

            case ({write_accept, read_accept})

                2'b10: begin
                    if (occupancy < DEPTH)
                        occupancy <= occupancy + 1'b1;
                end

                2'b01: begin
                    if (occupancy > 0)
                        occupancy <= occupancy - 1'b1;
                end

                2'b11: begin
                    occupancy <= occupancy;
                end

                default: begin
                    occupancy <= occupancy;
                end

            endcase

        end

    end

endmodule
