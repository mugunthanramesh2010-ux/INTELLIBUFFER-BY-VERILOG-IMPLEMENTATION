`timescale 1ns/1ps

module priority_arbiter #(
    parameter PORTS = 4,
    parameter INDEX_WIDTH = 2
)(
    input  wire [PORTS-1:0]       request,

    output reg  [PORTS-1:0]       grant,
    output reg                    grant_valid,
    output reg  [INDEX_WIDTH-1:0] grant_index
);

    integer i;
    reg found;

    // Lowest numbered requesting port has highest priority.
    always @* begin
        grant       = {PORTS{1'b0}};
        grant_valid = 1'b0;
        grant_index = {INDEX_WIDTH{1'b0}};
        found       = 1'b0;

        for (i = 0; i < PORTS; i = i + 1) begin
            if (!found && request[i]) begin
                grant[i]      = 1'b1;
                grant_valid   = 1'b1;
                grant_index   = i[INDEX_WIDTH-1:0];
                found         = 1'b1;
            end
        end
    end

endmodule
