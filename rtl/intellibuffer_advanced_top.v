
`timescale 1ns/1ps

module intellibuffer_advanced_top #(
    parameter DATA_WIDTH = 32,
    parameter DEPTH = 256,
    parameter ADDR_WIDTH = 8,
    parameter OCC_WIDTH = ADDR_WIDTH + 1,
    parameter COUNTER_WIDTH = 32
)(
    input wire clk,
    input wire reset,

    // WRITE BURST CONTROL
    input wire write_burst_start_valid,
    input wire [OCC_WIDTH-1:0] write_burst_length,
    output wire write_burst_start_ready,
    output wire write_burst_start_accept,
    output wire write_burst_busy,
    output wire write_burst_done,
    output wire write_burst_last,
    output wire write_burst_config_error,
    output wire [OCC_WIDTH-1:0] write_burst_count,

    // WRITE STREAM
    input wire write_valid,
    output wire write_ready,
    input wire [DATA_WIDTH-1:0] write_data,

    // READ BURST CONTROL
    input wire read_burst_start_valid,
    input wire [OCC_WIDTH-1:0] read_burst_length,
    output wire read_burst_start_ready,
    output wire read_burst_start_accept,
    output wire read_burst_busy,
    output wire read_burst_done,
    output wire read_burst_last,
    output wire read_burst_config_error,
    output wire [OCC_WIDTH-1:0] read_burst_count,

    // READ STREAM
    output wire read_valid,
    input wire read_ready,
    output wire [DATA_WIDTH-1:0] read_data,

    // FIFO CONFIGURATION
    input wire [OCC_WIDTH-1:0] almost_full_threshold,
    input wire [OCC_WIDTH-1:0] almost_empty_threshold,

    // FIFO STATUS
    output wire full,
    output wire empty,
    output wire almost_full,
    output wire almost_empty,
    output wire [OCC_WIDTH-1:0] occupancy,
    output wire overflow_pulse,
    output wire underflow_pulse,

    // PERFORMANCE TELEMETRY
    output wire [COUNTER_WIDTH-1:0] active_cycles,
    output wire [COUNTER_WIDTH-1:0] accepted_writes,
    output wire [COUNTER_WIDTH-1:0] accepted_reads,
    output wire [COUNTER_WIDTH-1:0] write_stall_cycles,
    output wire [COUNTER_WIDTH-1:0] read_stall_cycles,
    output wire [COUNTER_WIDTH-1:0] rejected_writes,
    output wire [COUNTER_WIDTH-1:0] rejected_reads,
    output wire [OCC_WIDTH-1:0] maximum_occupancy
);

    wire fifo_write_accept;
    wire fifo_read_accept;

    wire write_request;
    wire read_request;

    wire read_burst_transfer_ready;

    // Only issue writes during an active write burst.
    assign write_request = write_valid && write_burst_busy;

    // Read burst presents data while data is available.
    assign read_valid = !empty && read_burst_busy;

    // FIFO receives a read request only on a valid/ready handshake.
    assign read_request = read_valid && read_ready;

    // ------------------------------------------------
    // WRITE BURST CONTROLLER
    // ------------------------------------------------

    fifo_burst_controller #(
        .COUNT_WIDTH(OCC_WIDTH)
    ) write_burst_controller (
        .clk(clk),
        .reset(reset),

        .start_valid(write_burst_start_valid),
        .burst_length(write_burst_length),
        .start_ready(write_burst_start_ready),
        .start_accept(write_burst_start_accept),

        .transfer_valid(write_valid),
        .sink_ready(!full),
        .transfer_ready(write_ready),

        .beat_last(write_burst_last),
        .busy(write_burst_busy),
        .done(write_burst_done),
        .config_error(write_burst_config_error),

        .transferred_count(write_burst_count)
    );

    // ------------------------------------------------
    // READ BURST CONTROLLER
    // ------------------------------------------------

    fifo_burst_controller #(
        .COUNT_WIDTH(OCC_WIDTH)
    ) read_burst_controller (
        .clk(clk),
        .reset(reset),

        .start_valid(read_burst_start_valid),
        .burst_length(read_burst_length),
        .start_ready(read_burst_start_ready),
        .start_accept(read_burst_start_accept),

        .transfer_valid(!empty),
        .sink_ready(read_ready),
        .transfer_ready(read_burst_transfer_ready),

        .beat_last(read_burst_last),
        .busy(read_burst_busy),
        .done(read_burst_done),
        .config_error(read_burst_config_error),

        .transferred_count(read_burst_count)
    );

    // ------------------------------------------------
    // FIFO CORE
    // ------------------------------------------------

    fifo_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .OCC_WIDTH(OCC_WIDTH)
    ) fifo_core (
        .clk(clk),
        .reset(reset),

        .write_request(write_request),
        .write_data(write_data),

        .read_request(read_request),
        .read_data(read_data),

        .almost_full_threshold(almost_full_threshold),
        .almost_empty_threshold(almost_empty_threshold),

        .full(full),
        .empty(empty),
        .almost_full(almost_full),
        .almost_empty(almost_empty),

        .write_accept(fifo_write_accept),
        .read_accept(fifo_read_accept),

        .occupancy(occupancy),

        .overflow_pulse(overflow_pulse),
        .underflow_pulse(underflow_pulse)
    );

    // ------------------------------------------------
    // PERFORMANCE MONITOR
    // ------------------------------------------------

    fifo_performance_monitor #(
        .OCC_WIDTH(OCC_WIDTH),
        .COUNTER_WIDTH(COUNTER_WIDTH)
    ) performance_monitor (
        .clk(clk),
        .reset(reset),

        .occupancy(occupancy),

        .write_request(write_request),
        .write_accept(fifo_write_accept),

        .read_request(read_valid),
        .read_accept(fifo_read_accept),

        .active_cycles(active_cycles),
        .accepted_writes(accepted_writes),
        .accepted_reads(accepted_reads),

        .write_stall_cycles(write_stall_cycles),
        .read_stall_cycles(read_stall_cycles),

        .rejected_writes(rejected_writes),
        .rejected_reads(rejected_reads),

        .maximum_occupancy(maximum_occupancy)
    );

endmodule
