`timescale 1ns/1ps

module round_robin_arbiter #(
    parameter PORTS = 4,
    parameter INDEX_WIDTH = 2
)(
    input  wire                  clk,
    input  wire                  rst_n,

    input  wire [PORTS-1:0]      request,
    input  wire                  grant_accept,

    output reg  [PORTS-1:0]      grant,
    output reg                   grant_valid,
    output reg  [INDEX_WIDTH-1:0] grant_index
);

    reg [INDEX_WIDTH-1:0] priority_pointer;
    localparam integer LAST_INDEX = PORTS - 1;

    integer offset;
    integer candidate;
    reg found;

    // Search from the current priority pointer.
    always @* begin
        grant       = {PORTS{1'b0}};
        grant_valid = 1'b0;
        grant_index = {INDEX_WIDTH{1'b0}};
        found       = 1'b0;
        candidate   = 0;

        for (offset = 0; offset < PORTS; offset = offset + 1) begin
            candidate = {{(32-INDEX_WIDTH){1'b0}}, priority_pointer};
            candidate = candidate + offset;

            if (candidate >= PORTS)
                candidate = candidate - PORTS;

            if (!found && request[candidate]) begin
                grant[candidate] = 1'b1;
                grant_valid      = 1'b1;
                grant_index      = candidate[INDEX_WIDTH-1:0];
                found             = 1'b1;
            end
        end
    end

    // Advance only after the selected transfer is accepted.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            priority_pointer <= {INDEX_WIDTH{1'b0}};
        end
        else if (grant_valid && grant_accept) begin
            if (grant_index == LAST_INDEX[INDEX_WIDTH-1:0])
                priority_pointer <= {INDEX_WIDTH{1'b0}};
            else
                priority_pointer <= grant_index + 1'b1;
        end
    end

endmodule
