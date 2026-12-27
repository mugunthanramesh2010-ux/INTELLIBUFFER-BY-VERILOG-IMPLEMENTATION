`timescale 1ns/1ps

module fifo_burst_controller #(
    parameter COUNT_WIDTH = 9
)(
    input  wire                  clk,
    input  wire                  reset,

    input  wire                  start_valid,
    input  wire [COUNT_WIDTH-1:0] burst_length,
    output wire                  start_ready,
    output wire                  start_accept,

    input  wire                  transfer_valid,
    input  wire                  sink_ready,
    output wire                  transfer_ready,

    output wire                  beat_last,
    output reg                   busy,
    output reg                   done,
    output reg                   config_error,

    output reg [COUNT_WIDTH-1:0] transferred_count
);

    reg [COUNT_WIDTH-1:0] active_burst_length;

    wire transfer_fire;
    wire final_beat;

    assign start_ready  = !busy;

    assign start_accept = start_valid &&
                          start_ready &&
                          (burst_length != 0);

    assign transfer_ready = busy && sink_ready;

    assign transfer_fire = transfer_valid && transfer_ready;

    assign final_beat = (transferred_count ==
                         active_burst_length - 1'b1);

    assign beat_last = transfer_fire && final_beat;

    always @(posedge clk) begin

        if (reset) begin
            busy               <= 1'b0;
            done               <= 1'b0;
            config_error       <= 1'b0;
            transferred_count  <= {COUNT_WIDTH{1'b0}};
            active_burst_length <= {COUNT_WIDTH{1'b0}};
        end

        else begin

            // Pulses are cleared every cycle unless generated again.
            done         <= 1'b0;
            config_error <= 1'b0;

            // Accept a new burst only when idle.
            if (start_valid && start_ready) begin

                if (burst_length == 0) begin
                    config_error <= 1'b1;
                end

                else begin
                    busy                <= 1'b1;
                    active_burst_length <= burst_length;
                    transferred_count   <= {COUNT_WIDTH{1'b0}};
                end

            end

            // Count only successfully handshaken transfer beats.
            if (transfer_fire) begin

                transferred_count <= transferred_count + 1'b1;

                if (final_beat) begin
                    busy <= 1'b0;
                    done <= 1'b1;
                end

            end

        end

    end

endmodule
