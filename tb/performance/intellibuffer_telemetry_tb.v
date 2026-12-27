`timescale 1ns/1ps

module intellibuffer_telemetry_tb;

    parameter PORTS = 4;
    parameter CW = 32;
    parameter OW = 5;

    reg arst_n;
    reg [PORTS-1:0] s_clk;

    reg [PORTS-1:0] s_valid;
    reg [PORTS-1:0] s_ready;

    reg [PORTS*OW-1:0] stage_occupancy;
    reg [PORTS-1:0] stage_overflow_pulse;
    reg [PORTS-1:0] stage_underflow_pulse;

    reg m_clk;
    reg m_valid;
    reg m_ready;
    reg m_last;
    reg [1:0] selected_channel;

    wire [PORTS*CW-1:0] input_accepted_count;
    wire [PORTS*CW-1:0] input_stall_cycles;
    wire [PORTS*CW-1:0] input_overflow_count;
    wire [PORTS*CW-1:0] input_underflow_count;

    wire [PORTS*OW-1:0] occupancy_high_watermark;

    wire [PORTS*CW-1:0] output_accepted_count;
    wire [PORTS*CW-1:0] output_stall_cycles;
    wire [PORTS*CW-1:0] completed_packet_count;

    wire [PORTS*CW-1:0] input_throughput_1024;
    wire [PORTS*CW-1:0] output_throughput_1024;

    wire [CW-1:0] output_active_cycles;
    wire [CW-1:0] output_total_stall_cycles;
    wire [CW-1:0] output_total_accepted_beats;
    wire [CW-1:0] output_total_packets;

    integer passed;
    integer failed;

    // Independent input clocks.
    initial begin s_clk[0] = 0; forever #5  s_clk[0] = ~s_clk[0]; end
    initial begin s_clk[1] = 0; forever #7  s_clk[1] = ~s_clk[1]; end
    initial begin s_clk[2] = 0; forever #9  s_clk[2] = ~s_clk[2]; end
    initial begin s_clk[3] = 0; forever #11 s_clk[3] = ~s_clk[3]; end

    // Common output clock.
    initial begin
        m_clk = 0;
        forever #6 m_clk = ~m_clk;
    end

    intellibuffer_telemetry #(
        .PORTS(PORTS),
        .STAGE_OCC_WIDTH(OW),
        .COUNTER_WIDTH(CW),
        .INDEX_WIDTH(2)
    ) dut (
        .arst_n(arst_n),

        .s_clk(s_clk),
        .s_valid(s_valid),
        .s_ready(s_ready),

        .stage_occupancy(stage_occupancy),
        .stage_overflow_pulse(stage_overflow_pulse),
        .stage_underflow_pulse(stage_underflow_pulse),

        .m_clk(m_clk),
        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_last(m_last),
        .selected_channel(selected_channel),

        .input_accepted_count(input_accepted_count),
        .input_stall_cycles(input_stall_cycles),
        .input_overflow_count(input_overflow_count),
        .input_underflow_count(input_underflow_count),

        .occupancy_high_watermark(occupancy_high_watermark),

        .output_accepted_count(output_accepted_count),
        .output_stall_cycles(output_stall_cycles),
        .completed_packet_count(completed_packet_count),

        .input_throughput_1024(input_throughput_1024),
        .output_throughput_1024(output_throughput_1024),

        .output_active_cycles(output_active_cycles),
        .output_total_stall_cycles(output_total_stall_cycles),
        .output_total_accepted_beats(output_total_accepted_beats),
        .output_total_packets(output_total_packets)
    );

    task check;
        input condition;
        input string message;
        begin
            if (condition === 1'b1) begin
                passed = passed + 1;
                $display("[PASS] %s", message);
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] %s", message);
            end
        end
    endtask

    initial begin
        arst_n = 0;

        s_valid = 0;
        s_ready = 0;
        stage_occupancy = 0;
        stage_overflow_pulse = 0;
        stage_underflow_pulse = 0;

        m_valid = 0;
        m_ready = 0;
        m_last = 0;
        selected_channel = 0;

        passed = 0;
        failed = 0;

        // ----------------------------------------------------
        // RESET
        // ----------------------------------------------------

        repeat (5) @(posedge m_clk);
        #2 arst_n = 1;
        repeat (3) @(posedge m_clk);

        // ----------------------------------------------------
        // INPUT ACCEPTED TRANSFERS AND HIGH-WATERMARK
        // ----------------------------------------------------

        @(negedge s_clk[0]);
        s_valid[0] = 1;
        s_ready[0] = 1;
        stage_occupancy[0 +: OW] = 5'd3;

        repeat (3) @(posedge s_clk[0]);
        #1;

        check(
            input_accepted_count[0 +: CW] == 3,
            "Channel 0 counts three accepted input transfers."
        );

        check(
            occupancy_high_watermark[0 +: OW] == 3,
            "Channel 0 high-watermark records actual occupancy of three."
        );

        @(negedge s_clk[0]);
        s_valid[0] = 0;
        s_ready[0] = 0;

        @(negedge s_clk[1]);
        s_valid[1] = 1;
        s_ready[1] = 1;
        stage_occupancy[OW +: OW] = 5'd5;

        repeat (2) @(posedge s_clk[1]);
        #1;

        check(
            input_accepted_count[CW +: CW] == 2,
            "Channel 1 counts two accepted input transfers."
        );

        check(
            occupancy_high_watermark[OW +: OW] == 5,
            "Channel 1 high-watermark records actual occupancy of five."
        );

        @(negedge s_clk[1]);
        s_valid[1] = 0;
        s_ready[1] = 0;

        // ----------------------------------------------------
        // INPUT BACKPRESSURE
        // ----------------------------------------------------

        @(negedge s_clk[0]);
        s_valid[0] = 1;
        s_ready[0] = 0;

        repeat (2) @(posedge s_clk[0]);
        #1;

        check(
            input_stall_cycles[0 +: CW] == 2,
            "Input backpressure is counted separately from accepted transfers."
        );

        @(negedge s_clk[0]);
        s_valid[0] = 0;

        // ----------------------------------------------------
        // OVERFLOW AND UNDERFLOW EVENT COUNTERS
        // ----------------------------------------------------

        @(negedge s_clk[0]);
        stage_overflow_pulse[0] = 1;

        @(posedge s_clk[0]);
        #1;

        @(negedge s_clk[0]);
        stage_overflow_pulse[0] = 0;
        stage_underflow_pulse[0] = 1;

        @(posedge s_clk[0]);
        #1;

        check(
            input_overflow_count[0 +: CW] == 1,
            "Channel 0 overflow events are counted."
        );

        check(
            input_underflow_count[0 +: CW] == 1,
            "Channel 0 underflow events are counted separately."
        );

        @(negedge s_clk[0]);
        stage_underflow_pulse[0] = 0;

        // ----------------------------------------------------
        // OUTPUT BACKPRESSURE AND CHANNEL ATTRIBUTION
        // ----------------------------------------------------

        @(negedge m_clk);
        m_valid = 1;
        m_ready = 0;
        selected_channel = 2;

        repeat (3) @(posedge m_clk);
        #1;

        check(
            output_stall_cycles[2*CW +: CW] == 3,
            "Output stall cycles are attributed to channel 2."
        );

        check(
            output_total_stall_cycles == 3,
            "Global output stall counter records three cycles."
        );

        // Accept a final packet beat on channel 2.
        @(negedge m_clk);
        m_ready = 1;
        m_last = 1;

        @(posedge m_clk);
        #1;

        check(
            output_accepted_count[2*CW +: CW] == 1,
            "Accepted output beat is attributed to channel 2."
        );

        check(
            completed_packet_count[2*CW +: CW] == 1,
            "Channel 2 completed-packet counter increments."
        );

        check(
            output_total_packets == 1,
            "Global completed-packet counter increments."
        );

        // Accept a non-final beat on channel 1.
        @(negedge m_clk);
        selected_channel = 1;
        m_last = 0;

        @(posedge m_clk);
        #1;

        check(
            output_accepted_count[CW +: CW] == 1,
            "Accepted output beat is attributed to channel 1."
        );

        check(
            output_total_accepted_beats == 2,
            "Global accepted-output counter records two beats."
        );

        @(negedge m_clk);
        m_valid = 0;
        m_ready = 0;

        // ----------------------------------------------------
        // RESET VERIFICATION
        // ----------------------------------------------------

        #2 arst_n = 0;
        #2;

        check(
            input_accepted_count == 0 &&
            input_stall_cycles == 0 &&
            input_overflow_count == 0 &&
            input_underflow_count == 0,
            "Reset clears all input telemetry counters."
        );

        check(
            occupancy_high_watermark == 0,
            "Reset clears all occupancy high-watermarks."
        );

        check(
            output_accepted_count == 0 &&
            output_stall_cycles == 0 &&
            completed_packet_count == 0,
            "Reset clears all per-channel output counters."
        );

        check(
            output_total_accepted_beats == 0 &&
            output_total_stall_cycles == 0 &&
            output_total_packets == 0,
            "Reset clears global output telemetry."
        );

        // ----------------------------------------------------
        // 1024-CYCLE THROUGHPUT WINDOWS
        // ----------------------------------------------------

        #5 arst_n = 1;

        @(negedge s_clk[0]);
        s_valid[0] = 1;
        s_ready[0] = 1;

        @(negedge m_clk);
        m_valid = 1;
        m_ready = 1;
        m_last = 0;
        selected_channel = 0;

       fork
    begin
        repeat (2048) @(posedge s_clk[0]);
    end

    begin
        repeat (2048) @(posedge m_clk);
    end
join
        #2;

        check(
            input_throughput_1024[0 +: CW] == 1024,
            "Input throughput snapshot records 1024 beats per 1024 cycles."
        );

        check(
            output_throughput_1024[0 +: CW] == 1024,
            "Output throughput snapshot records 1024 beats per 1024 cycles."
        );
     check(
            output_total_accepted_beats == 2048,
           "Output total accepted-beat counter records 2048 transfers."
          );
        $display("");
        $display("==============================================");
        $display(" INTELLIBUFFER STAGE 8 TELEMETRY TEST");
        $display(" Passed checks : %0d", passed);
        $display(" Failed checks : %0d", failed);
        $display("==============================================");

        if (failed == 0) begin
    $display("[SUCCESS] ALL TELEMETRY TESTS PASSED.");
    $finish;
end
else begin
    $display("[FAILURE] TELEMETRY TESTS FAILED.");
    $fatal(1, "Stage 8 telemetry regression failed.");
end
    end

endmodule