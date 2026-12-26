
`timescale 1ns/1ps

module fifo_top #(
    parameter DATA_WIDTH = 32,
    parameter DEPTH = 256,
    parameter ADDR_WIDTH = 8,
    parameter OCC_WIDTH = ADDR_WIDTH + 1
)(
    input wire clk,
    input wire reset,

    // Write interface
    input wire write_request,
    input wire [DATA_WIDTH-1:0] write_data,

    // Read interface
    input wire read_request,
    output wire [DATA_WIDTH-1:0] read_data,

    // Programmable thresholds
    input wire [OCC_WIDTH-1:0] almost_full_threshold,
    input wire [OCC_WIDTH-1:0] almost_empty_threshold,

    // FIFO status
    output wire full,
    output wire empty,
    output wire almost_full,
    output wire almost_empty,

    // Accepted operations
    output wire write_accept,
    output wire read_accept,

    // Occupancy
    output wire [OCC_WIDTH-1:0] occupancy,

    // Error indicators
    output reg overflow_pulse,
    output reg underflow_pulse
);

    // ---------------------------------------------------------
    // INTERNAL POINTERS
    // ---------------------------------------------------------

    wire [ADDR_WIDTH-1:0] write_pointer;
    wire [ADDR_WIDTH-1:0] read_pointer;

    // ---------------------------------------------------------
    // FIFO STATUS LOGIC
    // ---------------------------------------------------------

    assign full = (occupancy == DEPTH);

    assign empty = (occupancy == 0);

    assign almost_full =
        (occupancy >= almost_full_threshold);

    assign almost_empty =
        (occupancy <= almost_empty_threshold);

    // ---------------------------------------------------------
    // WRITE CONTROLLER
    // ---------------------------------------------------------

    fifo_write_controller #(
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) write_controller (
        .clk(clk),
        .reset(reset),
        .write_request(write_request),
        .fifo_full(full),
        .write_pointer(write_pointer),
        .write_accept(write_accept)
    );

    // ---------------------------------------------------------
    // READ CONTROLLER
    // ---------------------------------------------------------

    fifo_read_controller #(
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) read_controller (
        .clk(clk),
        .reset(reset),
        .read_request(read_request),
        .fifo_empty(empty),
        .read_pointer(read_pointer),
        .read_accept(read_accept)
    );

    // ---------------------------------------------------------
    // FIFO MEMORY
    // ---------------------------------------------------------

    fifo_memory #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) memory (
        .clk(clk),
        .write_enable(write_accept),
        .write_address(write_pointer),
        .write_data(write_data),
        .read_address(read_pointer),
        .read_data(read_data)
    );

    // ---------------------------------------------------------
    // OCCUPANCY COUNTER
    // ---------------------------------------------------------

    fifo_occupancy #(
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .OCC_WIDTH(OCC_WIDTH)
    ) occupancy_controller (
        .clk(clk),
        .reset(reset),
        .write_accept(write_accept),
        .read_accept(read_accept),
        .occupancy(occupancy)
    );

    // ---------------------------------------------------------
    // OVERFLOW AND UNDERFLOW DETECTION
    // ---------------------------------------------------------

    always @(posedge clk) begin

        if (reset) begin
            overflow_pulse  <= 1'b0;
            underflow_pulse <= 1'b0;
        end

        else begin
            overflow_pulse <= write_request && full;

            underflow_pulse <= read_request && empty;
        end

    end

endmodule
