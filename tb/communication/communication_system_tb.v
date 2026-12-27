`timescale 1ns/1ps

module communication_system_tb;

    localparam PORTS = 4;
    localparam DATA_WIDTH = 32;
    localparam META_WIDTH = 8;
    localparam ADDR_WIDTH = 4;
    localparam INDEX_WIDTH = 2;

    localparam BEATS_PER_CHANNEL = 40;
    localparam PACKET_LENGTH = 4;
    localparam EXPECTED_TOTAL = PORTS * BEATS_PER_CHANNEL;
    localparam MAX_EXPECTED = 64;

    reg arst_n;
    reg [3:0] s_clk;
    reg m_clk;

    reg [3:0] s_valid;
    wire [3:0] s_ready;

    reg [127:0] s_data;
    reg [31:0] s_metadata;
    reg [3:0] s_last;

    wire m_valid;
    reg m_ready;

    wire [31:0] m_data;
    wire [7:0] m_metadata;
    wire m_last;

    reg arb_mode;

    wire [3:0] fifo_full;
    wire [3:0] fifo_empty;

    wire packet_locked;
    wire [1:0] selected_channel;

    reg drain_enable;
    integer ready_counter;

    integer phase_id;
    integer passed;
    integer errors;
    integer received_total;

    integer write_count [0:3];
    integer read_count [0:3];
    integer stall_count [0:3];

    reg [31:0] expected_data [0:3][0:MAX_EXPECTED-1];
    reg [7:0] expected_metadata [0:3][0:MAX_EXPECTED-1];
    reg expected_last [0:3][0:MAX_EXPECTED-1];

    reg [3:0] send_done;

    reg packet_active;
    integer active_packet_channel;

    integer i;
    integer channel_number;

    // ========================================================
    // FOUR INDEPENDENT INPUT CLOCKS
    // Periods: 10 ns, 14 ns, 18 ns, 22 ns.
    // Different initial phases avoid aligned clock edges.
    // ========================================================

    initial begin
        s_clk[0] = 1'b0;
        forever #5 s_clk[0] = ~s_clk[0];
    end

    initial begin
        s_clk[1] = 1'b0;
        #1;
        forever #7 s_clk[1] = ~s_clk[1];
    end

    initial begin
        s_clk[2] = 1'b0;
        #2;
        forever #9 s_clk[2] = ~s_clk[2];
    end

    initial begin
        s_clk[3] = 1'b0;
        #3;
        forever #11 s_clk[3] = ~s_clk[3];
    end

    // Common output clock: 12 ns period, separate phase.
    initial begin
        m_clk = 1'b0;
        #4;
        forever #6 m_clk = ~m_clk;
    end

    // ========================================================
    // DUT
    // ========================================================

    intellibuffer_communication_top #(
        .PORTS(PORTS),
        .DATA_WIDTH(DATA_WIDTH),
        .META_WIDTH(META_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .INDEX_WIDTH(INDEX_WIDTH)
    ) dut (
        .arst_n(arst_n),

        .s_clk(s_clk),
        .s_valid(s_valid),
        .s_ready(s_ready),
        .s_data(s_data),
        .s_metadata(s_metadata),
        .s_last(s_last),

        .m_clk(m_clk),
        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_data(m_data),
        .m_metadata(m_metadata),
        .m_last(m_last),

        .arb_mode(arb_mode),

        .fifo_full(fifo_full),
        .fifo_empty(fifo_empty),

        .packet_locked(packet_locked),
        .selected_channel(selected_channel)
    );

    // ========================================================
    // TEST REPORTING
    // ========================================================

    task check;
        input condition;
        input [8*120-1:0] message;
        begin
            if (condition === 1'b1) begin
                passed = passed + 1;
                $display("[PASS] %0s", message);
            end
            else begin
                errors = errors + 1;
                $display("[FAIL] %0s", message);
            end
        end
    endtask

    // ========================================================
    // SOURCE DRIVER
    //
    // Each source holds VALID and payload stable until
    // VALID && READY is sampled at its own rising clock edge.
    //
    // Data:
    // [31:28] channel ID
    // [27:24] phase ID
    // [23:0]  sequence number
    //
    // Metadata:
    // [7:4] channel ID
    // [3:0] sequence number low nibble
    //
    // EOP is asserted on every fourth beat.
    // ========================================================

    // ========================================================
    // SOURCE DRIVER
    //
    // Holds each beat stable until the independent input
    // monitor confirms an actual FIFO write handshake.
    // ========================================================

    // Explicit static clock references for each input channel.
    task wait_channel_negedge;
        input integer channel;
        begin
            case (channel)
                0: @(negedge s_clk[0]);
                1: @(negedge s_clk[1]);
                2: @(negedge s_clk[2]);
                3: @(negedge s_clk[3]);
                default: begin
                    $display("[FATAL] Invalid channel %0d", channel);
                    $finish;
                end
            endcase
        end
    endtask

    task wait_channel_posedge;
        input integer channel;
        begin
            case (channel)
                0: @(posedge s_clk[0]);
                1: @(posedge s_clk[1]);
                2: @(posedge s_clk[2]);
                3: @(posedge s_clk[3]);
                default: begin
                    $display("[FATAL] Invalid channel %0d", channel);
                    $finish;
                end
            endcase
        end
    endtask
    task automatic send_channel;
    input integer ch;

    integer seq;
    reg [31:0] payload;
    reg [7:0] metadata_value;
    reg last_value;

    begin
        for (seq = 0; seq < BEATS_PER_CHANNEL; seq = seq + 1) begin

            // Drive a new beat safely between active clock edges.
            wait_channel_negedge(ch);
            #1;

            payload =
                ((ch & 15) << 28) |
                ((phase_id & 15) << 24) |
                (seq & 24'hFFFFFF);

            metadata_value =
                ((ch & 15) << 4) |
                (seq & 15);

            last_value =
                ((seq % PACKET_LENGTH) == PACKET_LENGTH-1);

            s_data[ch*DATA_WIDTH +: DATA_WIDTH] = payload;
            s_metadata[ch*META_WIDTH +: META_WIDTH] = metadata_value;
            s_last[ch] = last_value;
            s_valid[ch] = 1'b1;

            $display(
                "[SOURCE_DRIVE] t=%0t ch=%0d seq=%0d data=%h meta=%h last=%b",
                $time,
                ch,
                seq,
                payload,
                metadata_value,
                last_value
            );

            // Wait for the actual input ready/valid handshake.
            // Do not advance the sequence until the FIFO accepts
            // this exact beat.
            // Sample READY away from the active clock edge.
            // Keep VALID and payload stable until READY is high.
            while (s_ready[ch] !== 1'b1) begin
                wait_channel_negedge(ch);
                #1;
            end

            // The next rising edge performs the FIFO handshake.
            wait_channel_posedge(ch);

        end

        // Remove VALID safely after the final accepted beat.
        wait_channel_negedge(ch);
        #1;

        s_valid[ch] = 1'b0;
        s_last[ch] = 1'b0;

        send_done[ch] = 1'b1;

        $display(
            "[SOURCE COMPLETE] Phase %0d, channel %0d, beats %0d",
            phase_id,
            ch,
            BEATS_PER_CHANNEL
        );
    end
endtask

    // ========================================================
    // INDEPENDENT INPUT HANDSHAKE MONITOR
    //
    // Sole owner of:
    //   write_count[]
    //   expected_data[][]
    //   expected_metadata[][]
    //   expected_last[][]
    //   stall_count[]
    //
    // A transaction is recorded only on actual wr_fire.
    // ========================================================

    genvar input_ch;

    generate
        for (input_ch = 0; input_ch < PORTS; input_ch = input_ch + 1) begin : INPUT_HANDSHAKE_MONITOR

            always @(posedge s_clk[input_ch]) begin

                if (!arst_n) begin
                    // Counters are initialized by the main
                    // regression controller after reset.
                end
                else begin

                    if (
                        dut.communication_bank.CHANNELS[input_ch]
                           .channel_fifo.channel_storage.stream_storage.wr_fire
                    ) begin

                        if (write_count[input_ch] < MAX_EXPECTED) begin

                            expected_data[input_ch][write_count[input_ch]] =
                                s_data[input_ch*DATA_WIDTH +: DATA_WIDTH];

                            expected_metadata[input_ch][write_count[input_ch]] =
                                s_metadata[input_ch*META_WIDTH +: META_WIDTH];

                            expected_last[input_ch][write_count[input_ch]] =
                                s_last[input_ch];

                            write_count[input_ch] = write_count[input_ch] + 1;

                        end
                        else begin

                            errors = errors + 1;

                            $display(
                                "[FAIL] Channel %0d exceeded scoreboard capacity",
                                input_ch
                            );

                        end

                    end
                    else if (s_valid[input_ch] && !s_ready[input_ch]) begin

                        stall_count[input_ch] = stall_count[input_ch] + 1;

                    end

                end

            end

        end
    endgenerate

    // ========================================================    // OUTPUT BACKPRESSURE GENERATOR
    //
    // During the initial fill interval, drain_enable=0 and
    // the output is stopped.
    //
    // During drain, one out of every five output cycles is
    // deliberately stalled.
    // ========================================================

    always @(negedge m_clk) begin

        if (!drain_enable) begin
            m_ready = 1'b0;
        end
        else begin
            ready_counter = ready_counter + 1;
            m_ready = ((ready_counter % 5) != 0);
        end

    end

    // ========================================================
    // OUTPUT SCOREBOARD
    //
    // Check:
    // 1. Channel identity
    // 2. Data integrity
    // 3. Metadata integrity
    // 4. EOP integrity
    // 5. Per-channel ordering
    // 6. No duplicate output
    // 7. No packet interleaving
    // ========================================================

    always @(posedge m_clk) begin

        if (arst_n && m_valid && m_ready) begin

            channel_number = m_data[31:28];

            received_total = received_total + 1;

            if (channel_number < 0 || channel_number >= PORTS) begin

                errors = errors + 1;

                $display(
                    "[FAIL] Invalid output channel ID: %0d",
                    channel_number
                );

            end
            else begin

                if (read_count[channel_number] >= write_count[channel_number]) begin

                    errors = errors + 1;

                    $display(
                        "[FAIL] Unexpected or duplicate output from channel %0d",
                        channel_number
                    );

                end
                else begin

                    if (
                        m_data !==
                        expected_data[channel_number][read_count[channel_number]]
                    ) begin

                        errors = errors + 1;

                        $display(
                            "[FAIL] DATA mismatch channel=%0d index=%0d actual=%h expected=%h",
                            channel_number,
                            read_count[channel_number],
                            m_data,
                            expected_data[channel_number][read_count[channel_number]]
                        );

                    end

                    if (
                        m_metadata !==
                        expected_metadata[channel_number][read_count[channel_number]]
                    ) begin

                        errors = errors + 1;

                        $display(
                            "[FAIL] METADATA mismatch channel=%0d index=%0d actual=%h expected=%h",
                            channel_number,
                            read_count[channel_number],
                            m_metadata,
                            expected_metadata[channel_number][read_count[channel_number]]
                        );

                    end

                    if (
                        m_last !==
                        expected_last[channel_number][read_count[channel_number]]
                    ) begin

                        errors = errors + 1;

                        $display(
                            "[FAIL] LAST mismatch channel=%0d index=%0d actual=%b expected=%b",
                            channel_number,
                            read_count[channel_number],
                            m_last,
                            expected_last[channel_number][read_count[channel_number]]
                        );

                    end

                    read_count[channel_number] =
                        read_count[channel_number] + 1;

                end

                // Packet interleaving check.
                if (!packet_active) begin

                    packet_active = 1'b1;
                    active_packet_channel = channel_number;

                end
                else if (active_packet_channel != channel_number) begin

                    errors = errors + 1;

                    $display(
                        "[FAIL] PACKET INTERLEAVING: active=%0d actual=%0d",
                        active_packet_channel,
                        channel_number
                    );

                end

                if (m_last)
                    packet_active = 1'b0;

            end

        end

    end

    // ========================================================
        // ========================================================
    // TEMPORARY FIFO WRITE-HANDSHAKE DIAGNOSTICS
    // ========================================================

    genvar dbg;

    generate
        for (dbg = 0; dbg < PORTS; dbg = dbg + 1) begin : WRITE_DEBUG

            always @(posedge s_clk[dbg]) begin
                if (arst_n && s_valid[dbg]) begin
                    $display(
                        "[WRDBG] t=%0t ch=%0d valid=%b ready=%b full=%b fire=%b wr_reset=%b wr_ptr=%0d wr_gray=%b rd_ptr=%0d rd_gray_sync=%b",
                        $time,
                        dbg,
                        s_valid[dbg],
                        s_ready[dbg],
                        fifo_full[dbg],
                        dut.communication_bank.CHANNELS[dbg].channel_fifo.channel_storage.stream_storage.wr_fire,
                        dut.communication_bank.CHANNELS[dbg].channel_fifo.channel_storage.stream_storage.wr_reset_n,
                        dut.communication_bank.CHANNELS[dbg].channel_fifo.channel_storage.stream_storage.wr_binary,
                        dut.communication_bank.CHANNELS[dbg].channel_fifo.channel_storage.stream_storage.wr_gray,
                        dut.communication_bank.CHANNELS[dbg].channel_fifo.channel_storage.stream_storage.rd_binary,
                        dut.communication_bank.CHANNELS[dbg].channel_fifo.channel_storage.stream_storage.rd_gray_sync
                    );
                end
            end

        end
    endgenerate
    // TEMPORARY ACCEPTED-TRANSACTION TRACE
    genvar trace_ch;
    generate
        for (trace_ch = 0; trace_ch < PORTS; trace_ch = trace_ch + 1) begin : TRANSACTION_TRACE

            always @(posedge s_clk[trace_ch]) begin
                if (dut.communication_bank.CHANNELS[trace_ch].channel_fifo.channel_storage.stream_storage.wr_fire) begin
                    $display(
                        "[WRITE_ACCEPT] t=%0t ch=%0d data=%h meta=%h last=%b ptr=%0d",
                        $time,
                        trace_ch,
                        s_data[trace_ch*DATA_WIDTH +: DATA_WIDTH],
                        s_metadata[trace_ch*META_WIDTH +: META_WIDTH],
                        s_last[trace_ch],
                        dut.communication_bank.CHANNELS[trace_ch].channel_fifo.channel_storage.stream_storage.wr_binary
                    );
                end
            end

        end
    endgenerate

    always @(posedge m_clk) begin
        if (m_valid && m_ready) begin
            $display(
                "[READ_ACCEPT] t=%0t ch=%0d data=%h meta=%h last=%b selected=%0d locked=%b",
                $time,
                m_data[31:28],
                m_data,
                m_metadata,
                m_last,
                dut.communication_bank.output_arbiter.selected_index,
                packet_locked
            );
        end
    end
    // READ-SIDE FIFO HANDSHAKE DIAGNOSTICS
    genvar rd_dbg;
    generate
        for (rd_dbg = 0; rd_dbg < PORTS; rd_dbg = rd_dbg + 1) begin : READ_DEBUG

            always @(posedge m_clk) begin
                if (arst_n &&
                    (selected_channel == rd_dbg) &&
                    (m_valid || m_ready)) begin

                    $display(
                        "[RDDBG] t=%0t ch=%0d top_valid=%b top_ready=%b top_fire=%b fifo_valid=%b fifo_ready=%b fifo_fire=%b rd_ptr=%0d rd_gray=%b empty=%b data=%h",
                        $time,
                        rd_dbg,
                        m_valid,
                        m_ready,
                        (m_valid && m_ready),
                        dut.communication_bank.CHANNELS[rd_dbg].channel_fifo.channel_storage.stream_storage.rd_valid,
                        dut.communication_bank.CHANNELS[rd_dbg].channel_fifo.channel_storage.stream_storage.rd_ready,
                        dut.communication_bank.CHANNELS[rd_dbg].channel_fifo.channel_storage.stream_storage.rd_fire,
                        dut.communication_bank.CHANNELS[rd_dbg].channel_fifo.channel_storage.stream_storage.rd_binary,
                        dut.communication_bank.CHANNELS[rd_dbg].channel_fifo.channel_storage.stream_storage.rd_gray,
                        dut.communication_bank.CHANNELS[rd_dbg].channel_fifo.channel_storage.stream_storage.rd_empty_reg,
                        m_data
                    );
                end
            end

        end
    endgenerate

// CHANNEL 1: MEMORY READ ADDRESS DIAGNOSTIC
always @(posedge m_clk) begin
    if (arst_n && selected_channel == 1 && m_valid && m_ready) begin
        $display(
            "[MEMDBG2] t=%0t ptr=%0d mem_word=%h fifo_word=%h top_data=%h",
            $time,
            dut.communication_bank.CHANNELS[1].channel_fifo.channel_storage.stream_storage.rd_binary[3:0],
            dut.communication_bank.CHANNELS[1].channel_fifo.channel_storage.stream_storage.memory[
                dut.communication_bank.CHANNELS[1].channel_fifo.channel_storage.stream_storage.rd_binary[3:0]
            ],
            dut.communication_bank.CHANNELS[1].channel_fifo.channel_storage.fifo_read_data,
            m_data
        );
    end
end


// CHANNEL 1: VERIFY MEMORY CONTENT IMMEDIATELY AFTER WRITE NBA
always @(posedge s_clk[1]) begin : POSTWRITE_CHANNEL_1
    reg [3:0]  captured_addr;
    reg [40:0] captured_word;

    if (
        arst_n &&
        dut.communication_bank.CHANNELS[1]
            .channel_fifo.channel_storage.stream_storage.wr_fire
    ) begin
        captured_addr =
            dut.communication_bank.CHANNELS[1]
                .channel_fifo.channel_storage.stream_storage.wr_binary[3:0];

        captured_word =
            dut.communication_bank.CHANNELS[1]
                .channel_fifo.channel_storage.stream_storage.wr_data;

        #1;

        if ($time >= 230 && $time <= 280) begin
            $display(
                "[POSTWRITE_CH1] t=%0t address=%0d accepted_word=%h stored_word=%h mem4=%h mem5=%h mem6=%h",
                $time,
                captured_addr,
                captured_word,
                dut.communication_bank.CHANNELS[1]
                    .channel_fifo.channel_storage.stream_storage.memory[captured_addr],
                dut.communication_bank.CHANNELS[1]
                    .channel_fifo.channel_storage.stream_storage.memory[4],
                dut.communication_bank.CHANNELS[1]
                    .channel_fifo.channel_storage.stream_storage.memory[5],
                dut.communication_bank.CHANNELS[1]
                    .channel_fifo.channel_storage.stream_storage.memory[6]
            );
        end
    end
end

// GLOBAL WATCHDOG
    // ========================================================

    initial begin
        #200000;
        $display("[FAILURE] GLOBAL SIMULATION TIMEOUT");
        $fatal(1, "Communication regression timed out.");
    end

    // ========================================================
    // MAIN REGRESSION
    //
    // Phase 0: Round-robin
    // Phase 1: Fixed priority
    //
    // Each phase:
    // 1. Reset all FIFO domains.
    // 2. Launch four independent source drivers.
    // 3. Hold output not-ready until all FIFOs fill.
    // 4. Check full and source backpressure.
    // 5. Enable intermittent output readiness.
    // 6. Drain all traffic.
    // 7. Check all per-channel counts.
    // ========================================================

    initial begin

        arst_n = 1'b0;

        s_valid = 4'b0000;
        s_data = 128'b0;
        s_metadata = 32'b0;
        s_last = 4'b0000;

        m_ready = 1'b0;
        arb_mode = 1'b0;

        drain_enable = 1'b0;
        ready_counter = 0;

        phase_id = 0;

        passed = 0;
        errors = 0;
        received_total = 0;

        send_done = 4'b0000;

        packet_active = 1'b0;
        active_packet_channel = 0;

        for (i = 0; i < PORTS; i = i + 1) begin
            write_count[i] = 0;
            read_count[i] = 0;
            stall_count[i] = 0;
        end

        repeat (5) @(posedge m_clk);

        for (phase_id = 0; phase_id < 2; phase_id = phase_id + 1) begin

            $display("");
            $display("==================================================");

            if (phase_id == 0) begin
                $display("PHASE 0: ROUND-ROBIN FOUR-CHANNEL CDC REGRESSION");
            end
            else begin
                $display("PHASE 1: FIXED-PRIORITY FOUR-CHANNEL CDC REGRESSION");
            end

            $display("==================================================");

            // Reset all domains before each phase.
            arst_n = 1'b0;

            arb_mode = (phase_id != 0);

            drain_enable = 1'b0;
            m_ready = 1'b0;

            s_valid = 4'b0000;
            s_last = 4'b0000;

            send_done = 4'b0000;

            received_total = 0;
            passed = 0;
            errors = 0;

            packet_active = 1'b0;
            active_packet_channel = 0;

            for (i = 0; i < PORTS; i = i + 1) begin
                write_count[i] = 0;
                read_count[i] = 0;
                stall_count[i] = 0;
            end

            repeat (8) @(posedge m_clk);

            #1;
            arst_n = 1'b1;

            // Launch all four independent source drivers.
            fork
                send_channel(0);
                send_channel(1);
                send_channel(2);
                send_channel(3);
            join_none

            // Hold output stopped while all four FIFOs fill.
            #1000;

            $display("");
            $display("[CHECK] FIFO full flags = %b", fifo_full);

            check(
                fifo_full === 4'b1111,
                "All four independent FIFOs reached full"
            );

            for (i = 0; i < PORTS; i = i + 1) begin

                $display(
                    "[CHECK] Channel %0d writes=%0d stalls=%0d",
                    i,
                    write_count[i],
                    stall_count[i]
                );

                check(
                    stall_count[i] > 0,
                    "Source-side backpressure observed"
                );

            end

            // Begin output draining with intermittent backpressure.
            drain_enable = 1'b1;

            // Wait until every source has completed.
            wait (send_done == 4'b1111);

            // Wait until every accepted source beat is received.
            wait (received_total == EXPECTED_TOTAL);

            repeat (8) @(posedge m_clk);

            $display("");
            $display("[CHECK] Phase %0d per-channel results", phase_id);

            for (i = 0; i < PORTS; i = i + 1) begin

                $display(
                    "[CHANNEL %0d] written=%0d read=%0d stalls=%0d",
                    i,
                    write_count[i],
                    read_count[i],
                    stall_count[i]
                );

                check(
                    write_count[i] == BEATS_PER_CHANNEL,
                    "Correct number of accepted input beats"
                );

                check(
                    read_count[i] == BEATS_PER_CHANNEL,
                    "No lost or duplicated output beats"
                );

            end

            check(
                received_total == EXPECTED_TOTAL,
                "Total output beat count is correct"
            );

            check(
                !packet_active,
                "Output ended at a packet boundary"
            );

            check(
                errors == 0,
                "No data, metadata, EOP, ordering, or interleaving errors"
            );

            if (errors == 0) begin

                if (phase_id == 0)
                    $display("[SUCCESS] ROUND-ROBIN CDC REGRESSION PASSED");
                else
                    $display("[SUCCESS] FIXED-PRIORITY CDC REGRESSION PASSED");

            end
            else begin

                $display(
                    "[FAILURE] Phase %0d has %0d errors",
                    phase_id,
                    errors
                );

                $fatal(1, "Communication phase failed.");

            end

            // Stop traffic and reset before the next arbitration mode.
            drain_enable = 1'b0;
            m_ready = 1'b0;

            arst_n = 1'b0;
            s_valid = 4'b0000;

            repeat (8) @(posedge m_clk);

        end

        $display("");
        $display("==================================================");
        $display("FINAL FOUR-CHANNEL COMMUNICATION REGRESSION");
        $display("==================================================");
        $display("[SUCCESS] ROUND-ROBIN PHASE PASSED");
        $display("[SUCCESS] FIXED-PRIORITY PHASE PASSED");
        $display("[SUCCESS] FOUR INDEPENDENT INPUT CLOCKS TESTED");
        $display("[SUCCESS] COMMON OUTPUT CLOCK TESTED");
        $display("[SUCCESS] FIFO FULL AND BACKPRESSURE TESTED");
        $display("[SUCCESS] DATA AND METADATA INTEGRITY TESTED");
        $display("[SUCCESS] PACKET BOUNDARIES AND ORDER TESTED");
        $display("[SUCCESS] LOSS AND DUPLICATION CHECKED");
        $display("[SUCCESS] PACKET INTERLEAVING CHECKED");
        $display("[SUCCESS] ALL COMMUNICATION REGRESSION TESTS PASSED");
        $display("==================================================");

        $finish;

    end

endmodule
