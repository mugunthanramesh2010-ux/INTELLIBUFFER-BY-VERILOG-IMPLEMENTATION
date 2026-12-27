`timescale 1ns/1ps


module intellibuffer_advanced_tb;

localparam DATA_WIDTH = 32;
localparam DEPTH = 8;
localparam ADDR_WIDTH = 3;
localparam OCC_WIDTH = 4;
localparam COUNTER_WIDTH = 16;

reg clk = 0;
reg reset = 1;

// WRITE BURST
reg write_burst_start_valid = 0;
reg [OCC_WIDTH-1:0] write_burst_length = 0;

wire write_burst_start_ready;
wire write_burst_start_accept;
wire write_burst_busy;
wire write_burst_done;
wire write_burst_last;
wire write_burst_config_error;
wire [OCC_WIDTH-1:0] write_burst_count;

// WRITE STREAM
reg write_valid = 0;
wire write_ready;
reg [DATA_WIDTH-1:0] write_data = 0;

// READ BURST
reg read_burst_start_valid = 0;
reg [OCC_WIDTH-1:0] read_burst_length = 0;

wire read_burst_start_ready;
wire read_burst_start_accept;
wire read_burst_busy;
wire read_burst_done;
wire read_burst_last;
wire read_burst_config_error;
wire [OCC_WIDTH-1:0] read_burst_count;

// READ STREAM
wire read_valid;
reg read_ready = 0;
wire [DATA_WIDTH-1:0] read_data;

// FIFO CONFIGURATION
reg [OCC_WIDTH-1:0] almost_full_threshold = 7;
reg [OCC_WIDTH-1:0] almost_empty_threshold = 1;

// FIFO STATUS
wire full;
wire empty;
wire almost_full;
wire almost_empty;
wire [OCC_WIDTH-1:0] occupancy;
wire overflow_pulse;
wire underflow_pulse;

// PERFORMANCE TELEMETRY
wire [COUNTER_WIDTH-1:0] active_cycles;
wire [COUNTER_WIDTH-1:0] accepted_writes;
wire [COUNTER_WIDTH-1:0] accepted_reads;
wire [COUNTER_WIDTH-1:0] write_stall_cycles;
wire [COUNTER_WIDTH-1:0] read_stall_cycles;
wire [COUNTER_WIDTH-1:0] rejected_writes;
wire [COUNTER_WIDTH-1:0] rejected_reads;
wire [OCC_WIDTH-1:0] maximum_occupancy;

integer passed = 0;
integer failed = 0;

reg [DATA_WIDTH-1:0] expected_data [0:7];

always #5 clk = ~clk;

// ------------------------------------------------
// DUT
// ------------------------------------------------

intellibuffer_advanced_top #(
.DATA_WIDTH(DATA_WIDTH),
.DEPTH(DEPTH),
.ADDR_WIDTH(ADDR_WIDTH),
.OCC_WIDTH(OCC_WIDTH),
.COUNTER_WIDTH(COUNTER_WIDTH)
) dut (
.clk(clk),
.reset(reset),

.write_burst_start_valid(write_burst_start_valid),
.write_burst_length(write_burst_length),
.write_burst_start_ready(write_burst_start_ready),
.write_burst_start_accept(write_burst_start_accept),
.write_burst_busy(write_burst_busy),
.write_burst_done(write_burst_done),
.write_burst_last(write_burst_last),
.write_burst_config_error(write_burst_config_error),
.write_burst_count(write_burst_count),

.write_valid(write_valid),
.write_ready(write_ready),
.write_data(write_data),

.read_burst_start_valid(read_burst_start_valid),
.read_burst_length(read_burst_length),
.read_burst_start_ready(read_burst_start_ready),
.read_burst_start_accept(read_burst_start_accept),
.read_burst_busy(read_burst_busy),
.read_burst_done(read_burst_done),
.read_burst_last(read_burst_last),
.read_burst_config_error(read_burst_config_error),
.read_burst_count(read_burst_count),

.read_valid(read_valid),
.read_ready(read_ready),
.read_data(read_data),

.almost_full_threshold(almost_full_threshold),
.almost_empty_threshold(almost_empty_threshold),

.full(full),
.empty(empty),
.almost_full(almost_full),
.almost_empty(almost_empty),
.occupancy(occupancy),

.overflow_pulse(overflow_pulse),
.underflow_pulse(underflow_pulse),

.active_cycles(active_cycles),
.accepted_writes(accepted_writes),
.accepted_reads(accepted_reads),

.write_stall_cycles(write_stall_cycles),
.read_stall_cycles(read_stall_cycles),

.rejected_writes(rejected_writes),
.rejected_reads(rejected_reads),

.maximum_occupancy(maximum_occupancy)
);

// ------------------------------------------------
// CHECK TASK
// ------------------------------------------------

task check;
input condition;
input [8*100-1:0] message;

begin
if (condition === 1'b1) begin
passed = passed + 1;
$display("[PASS] %0s", message);
end
else begin
failed = failed + 1;
$display("[FAIL] %0s", message);
end
end
endtask

// ------------------------------------------------
// START WRITE BURST
// ------------------------------------------------

task start_write_burst;
input [OCC_WIDTH-1:0] length;

begin
@(negedge clk);

write_burst_length = length;
write_burst_start_valid = 1;

@(posedge clk);
#1;

write_burst_start_valid = 0;
end
endtask

// ------------------------------------------------
// START READ BURST
// ------------------------------------------------

task start_read_burst;
input [OCC_WIDTH-1:0] length;

begin
@(negedge clk);

read_burst_length = length;
read_burst_start_valid = 1;

@(posedge clk);
#1;

read_burst_start_valid = 0;
end
endtask

// ------------------------------------------------
// SEND ONE WORD
// ------------------------------------------------

task send_word;
input [DATA_WIDTH-1:0] value;

begin
@(negedge clk);

write_data = value;
write_valid = 1;

while (write_ready !== 1'b1)
@(negedge clk);

@(posedge clk);
#1;

write_valid = 0;
end
endtask

// ------------------------------------------------
// RECEIVE ONE WORD
// ------------------------------------------------

task receive_word;
input [DATA_WIDTH-1:0] expected;

begin
@(negedge clk);

read_ready = 1;

while (read_valid !== 1'b1)
@(negedge clk);

check(read_data === expected,
"FIFO preserves data ordering and value");

@(posedge clk);
#1;

read_ready = 0;
end
endtask

// ------------------------------------------------
// MAIN TEST
// ------------------------------------------------

initial begin

$display("========================================");
$display(" INTELLIBUFFER ADVANCED INTEGRATION TEST");
$display("========================================");

expected_data[0] = 32'hA1000001;
expected_data[1] = 32'hA1000002;
expected_data[2] = 32'hA1000003;

// RESET
repeat (3) @(posedge clk);
#1;
reset = 0;

@(posedge clk);
#1;

check(empty && occupancy == 0,
"Reset initializes FIFO as empty");

// INVALID WRITE BURST
start_write_burst(0);

check(write_burst_config_error,
"Zero-length write burst reports configuration error");

// INVALID READ BURST
start_read_burst(0);

check(read_burst_config_error,
"Zero-length read burst reports configuration error");

// VALID WRITE BURST
start_write_burst(3);

check(write_burst_busy && write_burst_count == 0,
"Three-beat write burst starts");

send_word(expected_data[0]);

check(write_burst_count == 1,
"First write beat is accepted");

send_word(expected_data[1]);

check(write_burst_count == 2,
"Second write beat is accepted");

send_word(expected_data[2]);

check(occupancy == 3,
"Three words are stored in FIFO");

check(write_burst_done && !write_burst_busy,
"Write burst completes after three accepted beats");

check(write_burst_last == 0,
"Last-beat indicator returns low after completion");

// VALID READ BURST
start_read_burst(3);

check(read_burst_busy && read_burst_count == 0,
"Three-beat read burst starts");

receive_word(expected_data[0]);

check(read_burst_count == 1,
"First read beat is accepted");

receive_word(expected_data[1]);

check(read_burst_count == 2,
"Second read beat is accepted");

receive_word(expected_data[2]);

check(occupancy == 0,
"FIFO is empty after reading all three words");

check(read_burst_done && !read_burst_busy,
"Read burst completes after three accepted beats");

// TELEMETRY
check(accepted_writes == 3,
"Telemetry counts three accepted writes");

check(accepted_reads == 3,
"Telemetry counts three accepted reads");

check(maximum_occupancy == 3,
"Telemetry records peak occupancy of three");

check(empty && almost_empty,
"Empty and almost-empty status are correct");

check(write_burst_count == 3,
"Write burst transfer count is three");

check(read_burst_count == 3,
"Read burst transfer count is three");

// FINAL REPORT
$display("----------------------------------------");
$display("INTELLIBUFFER TEST SUMMARY");
$display("----------------------------------------");

$display("Passed: %0d", passed);
$display("Failed: %0d", failed);

if (failed == 0)
$display("[SUCCESS] ALL ADVANCED INTEGRATION TESTS PASSED");
else
$display("[FAILURE] ADVANCED INTEGRATION TESTS FAILED");

$display("========================================");

$finish;
end

// ------------------------------------------------
// SIMULATION TIMEOUT
// ------------------------------------------------

initial begin
#20000;

$display("[TIMEOUT] Simulation exceeded time limit");

$finish;
end

endmodule