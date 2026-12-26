
`timescale 1ns/1ps

module fifo_top_tb;

    parameter DATA_WIDTH = 32;
    parameter DEPTH = 8;
    parameter ADDR_WIDTH = 3;
    parameter OCC_WIDTH = 4;

    reg clk;
    reg reset;

    reg write_request;
    reg [DATA_WIDTH-1:0] write_data;

    reg read_request;

    reg [OCC_WIDTH-1:0] almost_full_threshold;
    reg [OCC_WIDTH-1:0] almost_empty_threshold;

    wire [DATA_WIDTH-1:0] read_data;

    wire full;
    wire empty;
    wire almost_full;
    wire almost_empty;

    wire write_accept;
    wire read_accept;

    wire [OCC_WIDTH-1:0] occupancy;

    wire overflow_pulse;
    wire underflow_pulse;

    integer passed;
    integer failed;

    // -------------------------------------------------
    // DUT
    // -------------------------------------------------

    fifo_top #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .OCC_WIDTH(OCC_WIDTH)
    ) dut (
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

        .write_accept(write_accept),
        .read_accept(read_accept),

        .occupancy(occupancy),

        .overflow_pulse(overflow_pulse),
        .underflow_pulse(underflow_pulse)
    );

    // -------------------------------------------------
    // CLOCK
    // -------------------------------------------------

    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------
    // CHECK TASK
    // -------------------------------------------------

    task check_value;
        input condition;
        input [255:0] test_name;

        begin

            if (condition === 1'b1) begin
                $display("[PASS] %0s", test_name);
                passed = passed + 1;
            end

            else begin
                $display("[FAIL] %0s", test_name);
                failed = failed + 1;
            end

        end
    endtask

    // -------------------------------------------------
    // WRITE TASK
    // -------------------------------------------------

    task send_write;
        input [DATA_WIDTH-1:0] data;

        begin

            @(negedge clk);

            write_request = 1'b1;
            write_data = data;

            @(posedge clk);
            #1;

            @(negedge clk);
            write_request = 1'b0;

        end
    endtask

    // -------------------------------------------------
    // READ TASK
    // -------------------------------------------------

    task send_read;

        begin

            @(negedge clk);

            read_request = 1'b1;

            @(posedge clk);
            #1;

            @(negedge clk);
            read_request = 1'b0;

        end
    endtask

    // -------------------------------------------------
    // MAIN TEST
    // -------------------------------------------------

    initial begin

        $display("");
        $display("========================================");
        $display(" INTELLIBUFFER INTEGRATION TEST");
        $display("========================================");

        passed = 0;
        failed = 0;

        reset = 1'b1;

        write_request = 1'b0;
        write_data = 0;
        read_request = 1'b0;

        almost_full_threshold = 4'd6;
        almost_empty_threshold = 4'd1;

        // TEST 1: RESET
        @(posedge clk);
        #1;

        check_value(occupancy == 0,
                    "Reset clears occupancy");

        check_value(empty == 1,
                    "FIFO is empty after reset");

        check_value(full == 0,
                    "FIFO is not full after reset");

        // Release reset
        @(negedge clk);
        reset = 1'b0;

        // TEST 2: UNDERFLOW PROTECTION
        @(negedge clk);
        read_request = 1'b1;

        @(posedge clk);
        #1;

        check_value(underflow_pulse == 1,
                    "Empty FIFO detects underflow");

        check_value(occupancy == 0,
                    "Underflow does not change occupancy");

        @(negedge clk);
        read_request = 1'b0;

        // TEST 3: WRITE OPERATIONS
        send_write(32'h11111111);
        send_write(32'h22222222);

        check_value(occupancy == 2,
                    "Two writes produce occupancy of two");

        check_value(almost_empty == 0,
                    "Almost-empty clears above threshold");

        // TEST 4: DATA ORDER
        check_value(read_data == 32'h11111111,
                    "First stored word is at FIFO head");

        // TEST 5: SIMULTANEOUS READ AND WRITE
        @(negedge clk);

        write_request = 1'b1;
        write_data = 32'h33333333;
        read_request = 1'b1;

        #1;

        check_value(write_accept && read_accept,
                    "Simultaneous read and write are accepted");

        @(posedge clk);
        #1;

        check_value(occupancy == 2,
                    "Simultaneous read and write preserve occupancy");

        @(negedge clk);

        write_request = 1'b0;
        read_request = 1'b0;

        check_value(read_data == 32'h22222222,
                    "Read pointer advances to next stored word");

        // TEST 6: FILL FIFO
        send_write(32'h44444444);
        send_write(32'h55555555);
        send_write(32'h66666666);
        send_write(32'h77777777);
        send_write(32'h88888888);
        send_write(32'h99999999);

        check_value(occupancy == 8,
                    "FIFO reaches maximum capacity");

        check_value(full == 1,
                    "Full flag activates");

        check_value(almost_full == 1,
                    "Almost-full flag activates");

        // TEST 7: OVERFLOW PROTECTION
        @(negedge clk);

        write_request = 1'b1;
        write_data = 32'hAAAAAAAA;

        @(posedge clk);
        #1;

        check_value(overflow_pulse == 1,
                    "Full FIFO detects overflow");

        check_value(occupancy == 8,
                    "Overflow does not increase occupancy");

        @(negedge clk);
        write_request = 1'b0;

        // TEST 8: FULL FIFO SIMULTANEOUS REQUEST
        @(negedge clk);

        write_request = 1'b1;
        write_data = 32'hBBBBBBBB;
        read_request = 1'b1;

        #1;

        check_value(write_accept == 0,
                    "Write blocked while FIFO is full");

        check_value(read_accept == 1,
                    "Read accepted while FIFO is full");

        @(posedge clk);
        #1;

        check_value(occupancy == 7,
                    "Read from full FIFO reduces occupancy");

        @(negedge clk);

        write_request = 1'b0;
        read_request = 1'b0;

        // TEST 9: EMPTY FIFO AFTER DRAINING
        repeat (7) begin
            send_read();
        end

        check_value(occupancy == 0,
                    "Reading all remaining words empties FIFO");

        check_value(empty == 1,
                    "Empty flag activates after draining");

        check_value(almost_empty == 1,
                    "Almost-empty flag activates");

        // FINAL REPORT
        $display("");
        $display("========================================");
        $display(" INTELLIBUFFER TEST SUMMARY");
        $display("========================================");

        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0)
            $display("[SUCCESS] ALL FIFO TESTS PASSED");
        else
            $display("[FAILURE] FIFO TESTS FAILED");

        $display("========================================");

        $finish;

    end

endmodule
