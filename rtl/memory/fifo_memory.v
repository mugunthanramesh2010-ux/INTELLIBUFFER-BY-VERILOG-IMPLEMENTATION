`timescale 1ns/1ps

module fifo_memory #(
    parameter DATA_WIDTH = 32,
    parameter DEPTH      = 256,
    parameter ADDR_WIDTH = 8
)(
    input  wire                  clk,
    input  wire                  write_enable,
    input  wire [ADDR_WIDTH-1:0] write_address,
    input  wire [DATA_WIDTH-1:0] write_data,

    input  wire [ADDR_WIDTH-1:0] read_address,
    output wire [DATA_WIDTH-1:0] read_data
);

    // FIFO storage array
    reg [DATA_WIDTH-1:0] memory [0:DEPTH-1];

    // Synchronous memory write
    always @(posedge clk) begin
        if (write_enable && (write_address < DEPTH)) begin
            memory[write_address] <= write_data;
        end
    end

    // Asynchronous memory read
    assign read_data = (read_address < DEPTH)
                     ? memory[read_address]
                     : {DATA_WIDTH{1'b0}};

endmodule
