`timescale 1ns/1ps

module fifo_memory_tb;

    parameter DATA_WIDTH = 32;
    parameter DEPTH      = 256;
    parameter ADDR_WIDTH = 8;

    reg clk;
    reg write_enable;
    reg [ADDR_WIDTH-1:0] write_address;
    reg [DATA_WIDTH-1:0] write_data;
    reg [ADDR_WIDTH-1:0] read_address;

    wire [DATA_WIDTH-1:0] read_data;

    integer passed;
    integer failed;

    fifo_memory #(
        .DATA_WIDTH(DATA_WIDTH),
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH)
    ) dut (
        .clk(clk),
        .write_enable(write_enable),
        .write_address(write_address),
        .write_data(write_data),
        .read_address(read_address),
        .read_data(read_data)
    );

    // 10 ns clock period
    initial clk = 1'b0;
    always #5 clk = ~clk;

    // Write helper task
    task write_word;
        input [ADDR_WIDTH-1:0] address;
        input [DATA_WIDTH-1:0] data;
        begin
            @(negedge clk);
            write_enable = 1'b1;
            write_address = address;
            write_data = data;

            @(posedge clk);
            #1;
            write_enable = 1'b0;
        end
    endtask

    // Read and compare helper task
    task check_word;
        input [ADDR_WIDTH-1:0] address;
        input [DATA_WIDTH-1:0] expected;
        begin
            @(negedge clk);
            read_address = address;
            #1;

            if (read_data === expected) begin
                $display("[PASS] Address %0d: Data = %h",
                         address, read_data);
                passed = passed + 1;
            end
            else begin
                $display("[FAIL] Address %0d: Expected %h, Got %h",
                         address, expected, read_data);
                failed = failed + 1;
            end
        end
    endtask

    initial begin

        $display("");
        $display("========================================");
        $display(" INTELLIBUFFER FIFO MEMORY TESTBENCH");
        $display("========================================");

        clk = 0;
        write_enable = 0;
        write_address = 0;
        write_data = 0;
        read_address = 0;

        passed = 0;
        failed = 0;

        // TEST 1: Write three different words
        $display("\nTEST 1: Memory write operations");

        write_word(8'd0,  32'h12345678);
        write_word(8'd5,  32'hABCDEF01);
        write_word(8'd10, 32'hDEADBEEF);

        $display("[PASS] Three write operations completed");
        passed = passed + 1;

        // TEST 2: Read back written words
        $display("\nTEST 2: Memory read operations");

        check_word(8'd0,  32'h12345678);
        check_word(8'd5,  32'hABCDEF01);
        check_word(8'd10, 32'hDEADBEEF);

        // TEST 3: Write to another address
        $display("\nTEST 3: Independent address preservation");

        write_word(8'd20, 32'hCAFEBABE);

        check_word(8'd0,  32'h12345678);
        check_word(8'd20, 32'hCAFEBABE);

        // TEST 4: Disabled write must not modify memory
        $display("\nTEST 4: Write enable protection");

        @(negedge clk);
        write_enable = 1'b0;
        write_address = 8'd0;
        write_data = 32'hFFFFFFFF;

        @(posedge clk);
        #1;

        check_word(8'd0, 32'h12345678);

        // Final report
        $display("\n========================================");
        $display(" FIFO MEMORY TEST SUMMARY");
        $display("========================================");
        $display("Passed: %0d", passed);
        $display("Failed: %0d", failed);

        if (failed == 0) begin
            $display("[SUCCESS] ALL MEMORY TESTS PASSED");
        end
        else begin
            $display("[FAILURE] MEMORY TESTS FAILED");
        end

        $display("========================================");

        $finish;
    end

endmodule
