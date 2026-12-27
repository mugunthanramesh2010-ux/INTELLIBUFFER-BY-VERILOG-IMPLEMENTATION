`timescale 1ns/1ps

module priority_arbiter_tb;

    reg [3:0] request;

    wire [3:0] grant;
    wire grant_valid;
    wire [1:0] grant_index;

    integer passed;
    integer failed;

    priority_arbiter #(
        .PORTS(4),
        .INDEX_WIDTH(2)
    ) dut (
        .request(request),
        .grant(grant),
        .grant_valid(grant_valid),
        .grant_index(grant_index)
    );

    task check_priority;
        input [3:0] test_request;
        input expected_valid;
        input [1:0] expected_index;
        input [3:0] expected_grant;
        begin
            request = test_request;
            #1;

            if (grant_valid == expected_valid &&
                grant_index == expected_index &&
                grant == expected_grant) begin
                passed = passed + 1;
                $display("[PASS] Priority request=%b grant=%b",
                         test_request, grant);
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] Request=%b expected=%b actual=%b",
                         test_request, expected_grant, grant);
            end
        end
    endtask

    initial begin
        request = 0;
        passed = 0;
        failed = 0;

        check_priority(4'b0000, 1'b0, 2'd0, 4'b0000);
        check_priority(4'b0001, 1'b1, 2'd0, 4'b0001);
        check_priority(4'b0010, 1'b1, 2'd1, 4'b0010);
        check_priority(4'b0100, 1'b1, 2'd2, 4'b0100);
        check_priority(4'b1000, 1'b1, 2'd3, 4'b1000);

        // Multiple requests: lowest numbered request must win.
        check_priority(4'b1111, 1'b1, 2'd0, 4'b0001);
        check_priority(4'b1110, 1'b1, 2'd1, 4'b0010);
        check_priority(4'b1100, 1'b1, 2'd2, 4'b0100);
        check_priority(4'b1010, 1'b1, 2'd1, 4'b0010);
        check_priority(4'b1001, 1'b1, 2'd0, 4'b0001);

        $display("");
        $display("Priority Passed: %0d", passed);
        $display("Priority Failed: %0d", failed);

        if (failed == 0)
            $display("[SUCCESS] PRIORITY ARBITER TESTS PASSED");
        else
            $display("[FAILURE] PRIORITY ARBITER TESTS FAILED");

        $finish;
    end

endmodule
