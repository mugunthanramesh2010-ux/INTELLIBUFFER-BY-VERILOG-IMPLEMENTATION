`timescale 1ns/1ps

module fifo_performance_monitor #(
    parameter OCC_WIDTH = 9,
    parameter COUNTER_WIDTH = 32
)(
    input wire clk,
    input wire reset,

    input wire [OCC_WIDTH-1:0] occupancy,

    input wire write_request,
    input wire write_accept,

    input wire read_request,
    input wire read_accept,

    output reg [COUNTER_WIDTH-1:0] active_cycles,
    output reg [COUNTER_WIDTH-1:0] accepted_writes,
    output reg [COUNTER_WIDTH-1:0] accepted_reads,

    output reg [COUNTER_WIDTH-1:0] write_stall_cycles,
    output reg [COUNTER_WIDTH-1:0] read_stall_cycles,

    output reg [COUNTER_WIDTH-1:0] rejected_writes,
    output reg [COUNTER_WIDTH-1:0] rejected_reads,

    output reg [OCC_WIDTH-1:0] maximum_occupancy
);

    always @(posedge clk) begin

        if (reset) begin

            active_cycles      <= {COUNTER_WIDTH{1'b0}};
            accepted_writes    <= {COUNTER_WIDTH{1'b0}};
            accepted_reads     <= {COUNTER_WIDTH{1'b0}};

            write_stall_cycles <= {COUNTER_WIDTH{1'b0}};
            read_stall_cycles  <= {COUNTER_WIDTH{1'b0}};

            rejected_writes    <= {COUNTER_WIDTH{1'b0}};
            rejected_reads     <= {COUNTER_WIDTH{1'b0}};

            maximum_occupancy  <= {OCC_WIDTH{1'b0}};

        end

        else begin

            active_cycles <= active_cycles + 1'b1;

            // Count successfully accepted write operations.
            if (write_accept)
                accepted_writes <= accepted_writes + 1'b1;

            // Count successfully accepted read operations.
            if (read_accept)
                accepted_reads <= accepted_reads + 1'b1;

            // Count cycles in which write requests are blocked.
            if (write_request && !write_accept)
                write_stall_cycles <= write_stall_cycles + 1'b1;

            // Count cycles in which read requests are blocked.
            if (read_request && !read_accept)
                read_stall_cycles <= read_stall_cycles + 1'b1;

            // Count rejected write requests.
            if (write_request && !write_accept)
                rejected_writes <= rejected_writes + 1'b1;

            // Count rejected read requests.
            if (read_request && !read_accept)
                rejected_reads <= rejected_reads + 1'b1;

            // Record the highest observed FIFO occupancy.
            if (occupancy > maximum_occupancy)
                maximum_occupancy <= occupancy;

        end

    end

endmodule
