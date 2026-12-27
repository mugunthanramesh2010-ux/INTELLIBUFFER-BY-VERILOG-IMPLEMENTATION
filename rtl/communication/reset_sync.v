`timescale 1ns/1ps

module reset_sync (
    input  wire clk,
    input  wire arst_n,
    output wire srst_n
);

    (* ASYNC_REG = "TRUE" *) reg reset_stage1;
    (* ASYNC_REG = "TRUE" *) reg reset_stage2;

    always @(posedge clk or negedge arst_n) begin
        if (!arst_n) begin
            reset_stage1 <= 1'b0;
            reset_stage2 <= 1'b0;
        end
        else begin
            reset_stage1 <= 1'b1;
            reset_stage2 <= reset_stage1;
        end
    end

    assign srst_n = reset_stage2;

endmodule
