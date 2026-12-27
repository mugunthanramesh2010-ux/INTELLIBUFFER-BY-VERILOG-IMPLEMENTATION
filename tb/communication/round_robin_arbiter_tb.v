`timescale 1ns/1ps

module round_robin_arbiter_tb;

    reg clk;
    reg rst_n;
    reg [3:0] request;
    reg grant_accept;

    wire [3:0] grant;
    wire grant_valid;
    wire [1:0] grant_index;

    integer passed;
    integer failed;

    round_robin_arbiter #(
        .PORTS(4),
        .INDEX_WIDTH(2)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .request(request),
        .grant_accept(grant_accept),
        .grant(grant),
        .grant_valid(grant_valid),
        .grant_index(grant_index)
    );

    always #5 clk = ~clk;

    task check_grant;
        input [1:0] expected_index;
        input [3:0] expected_onehot;
        begin
            #1;
            if (grant_valid &&
                grant_index == expected_index &&
                grant == expected_onehot) begin
                passed = passed + 1;
                $display("[PASS] RR expected channel %0d", expected_index);
            end
            else begin
                failed = failed + 1;
                $display("[FAIL] RR expected index=%0d grant=%b valid=%b",
                         expected_index, grant, grant_valid);
            end
        end
    endtask

    task accept_current_grant;
        begin
            grant_accept = 1'b1;
            @(posedge clk);
            #1;
            grant_accept = 1'b0;
        end
    endtask

    initial begin
        clk = 0;
        rst_n = 0;
        request = 0;
        grant_accept = 0;
        passed = 0;
        failed = 0;

        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1;

        // All channels continuously request.
        request = 4'b1111;

        check_grant(0, 4'b0001);
        accept_current_grant();

        check_grant(1, 4'b0010);
        accept_current_grant();

        check_grant(2, 4'b0100);
        accept_current_grant();

        check_grant(3, 4'b1000);
        accept_current_grant();

        check_grant(0, 4'b0001);
        accept_current_grant();

        // Sparse requests: begin at channel 1, then wrap to channel 3.
        request = 4'b1010;
        check_grant(1, 4'b0010);
        accept_current_grant();

        check_grant(3, 4'b1000);
        accept_current_grant();

        // No requests.
        request = 4'b0000;
        #1;
        if (!grant_valid && grant == 4'b0000) begin
            passed = passed + 1;
            $display("[PASS] RR no-request condition");
        end
        else begin
            failed = failed + 1;
            $display("[FAIL] RR no-request condition");
        end

        $display("");
        $display("Round-robin Passed: %0d", passed);
        $display("Round-robin Failed: %0d", failed);

        if (failed == 0)
            $display("[SUCCESS] ROUND-ROBIN ARBITER TESTS PASSED");
        else
            $display("[FAILURE] ROUND-ROBIN ARBITER TESTS FAILED");

        $finish;
    end

endmodule
