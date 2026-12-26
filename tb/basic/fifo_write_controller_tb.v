
`timescale 1ns/1ps

module fifo_write_controller_tb;

    parameter DEPTH = 256;
    parameter ADDR_WIDTH = 8;

    reg clk;
    reg reset;
    reg write_request;
    reg fifo_full;

    wire [ADDR_WIDTH-1:0] write_pointer;
    wire write_accept;

    integer passed;
    integer failed;

    fifo_write_controller #(
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dut (
        .clk(clk),
        .reset(reset),
        .write_request(write_request),
        .fifo_full(fifo_full),
        .write_pointer(write_pointer),
        .write_accept(write_accept)
    );

    initial clk = 0;
    always #5 clk = ~clk;

    task check_pointer;
        input [ADDR_WIDTH-1:0] expected;
        input [255:0] test_name;
        begin
            #1;
            if (write_pointer === expected) begin
                $display("[PASS] %0s | Pointer = %0d",
                         test_name, write_pointer);
                passed = passed + 1;
            end
            else begin
                $display("[FAIL] %0s | Expected = %0d, Got = %0d",
                         test_name, expected, write_pointer);
                failed = failed + 1;
            end
        end
    endtask

    initial begin

        $display("");
        $display("========================================");
        $display(" INTELLIBUFFER WRITE CONTROLLER TEST");
        $display("========================================");

        reset = 1;
        write_request = 0;
        fifo_full = 0;

        passed = 0;
        failed = 0;

        // TEST 1: Reset
        @(posedge clk);
        #1;
        check_pointer(0, "Reset initializes pointer");

        // TEST 2: First accepted write
        @(negedge clk);
        reset = 0;
        write_request = 1;

        @(posedge clk);
        #1;
        check_pointer(1, "First write increments pointer");

        // TEST 3: Second accepted write
        @(posedge clk);
        #1;
        check_pointer(2, "Second write increments pointer");

        // TEST 4: Full FIFO protection
        @(negedge clk);
        fifo_full = 1;

        #1;
        if (write_accept == 0) begin
            $display("[PASS] Full FIFO blocks write acceptance");
            passed = passed + 1;
        end
        else begin
            $display("[FAIL] Full FIFO accepted a write");
            failed = failed + 1;
        end

        @(posedge clk);
        #1;
        check_pointer(2, "Pointer holds when FIFO is full");

        // TEST 5: No write request
        @(negedge clk);
        fifo_full = 0;
        write_request = 0;

        @(posedge clk);
        #1;
        check_pointer(2, "Pointer holds without write request");

        // TEST 6: Pointer wraparound
        @(negedge clk);
        dut.write_pointer = 8'd255;
        write_request = 1;

        @(posedge clk);
        #1;
        check_pointer(0, "Pointer wraps from 255 to 0");

        // FINAL REPORT
        $display("");
        $display("========================================");
        $display(" WRITE CONTROLLER TEST SUMMARY");
        $display("========================================");
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0)
            $display("[SUCCESS] ALL WRITE CONTROLLER TESTS PASSED");
        else
            $display("[FAILURE] WRITE CONTROLLER TESTS FAILED");

        $display("========================================");

        $finish;
    end

endmodule
