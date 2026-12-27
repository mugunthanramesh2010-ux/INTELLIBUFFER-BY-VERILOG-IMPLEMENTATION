`timescale 1ns/1ps

module fifo_ecc_top #(
    parameter DATA_WIDTH = 32,
    parameter DEPTH = 256,
    parameter ADDR_WIDTH = 8,
    parameter OCC_WIDTH = ADDR_WIDTH + 1,
    parameter CODE_WIDTH = 39,
    parameter COUNTER_WIDTH = 32
)(
    input wire clk,
    input wire reset,

    // FIFO WRITE INTERFACE
    input wire write_request,
    input wire [DATA_WIDTH-1:0] write_data,
    output wire write_accept,

    // FIFO READ INTERFACE
    input wire read_request,
    output wire read_valid,
    output wire [DATA_WIDTH-1:0] read_data,
    output wire read_accept,

    // FIFO CONFIGURATION
    input wire [OCC_WIDTH-1:0] almost_full_threshold,
    input wire [OCC_WIDTH-1:0] almost_empty_threshold,

    // FIFO STATUS
    output wire full,
    output wire empty,
    output wire almost_full,
    output wire almost_empty,
    output reg [OCC_WIDTH-1:0] occupancy,

    output reg overflow_pulse,
    output reg underflow_pulse,

    // ECC STATUS
    output reg corrected_error_pulse,
    output reg uncorrectable_error_pulse,

    output wire decoder_corrected,
    output wire decoder_uncorrectable,
    output wire [5:0] syndrome,

    // ECC ERROR COUNTERS
    output reg [COUNTER_WIDTH-1:0] corrected_error_count,
    output reg [COUNTER_WIDTH-1:0] uncorrectable_error_count,

    // FAULT INJECTION INTERFACE
    input wire fault_inject_valid,
    input wire [ADDR_WIDTH-1:0] fault_inject_address,
    input wire [5:0] fault_inject_bit_index,
    output wire fault_inject_accept,
    output reg [COUNTER_WIDTH-1:0] injected_fault_count,

    // TRUSTED REPAIR INTERFACE
    input wire repair_valid,
    input wire [ADDR_WIDTH-1:0] repair_address,
    input wire [DATA_WIDTH-1:0] repair_data,
    output wire repair_accept,

    output reg repair_event_pulse,
    output reg repair_rejected_pulse,

    output reg [COUNTER_WIDTH-1:0] repair_count,
    output reg [COUNTER_WIDTH-1:0] repair_rejected_count,

    // FIFO POINTER STATUS
    output reg [ADDR_WIDTH-1:0] write_pointer,
    output reg [ADDR_WIDTH-1:0] read_pointer,

    // RECOVERY / DIAGNOSTIC STATUS
    output reg recovery_event_pulse,
    output reg [COUNTER_WIDTH-1:0] recovery_event_count
);

    // =================================================
    // INTERNAL SIGNALS
    // =================================================

    wire [CODE_WIDTH-1:0] encoded_codeword;
    wire [CODE_WIDTH-1:0] repair_encoded_codeword;
    wire [CODE_WIDTH-1:0] stored_codeword;

    wire [DATA_WIDTH-1:0] decoded_data;

    wire memory_fault_enable;

    wire fault_targets_read_head;

    wire internal_read_valid;
    wire internal_read_accept;
    wire internal_write_accept;
    wire internal_fault_accept;

    wire internal_repair_request;
    wire internal_repair_accept;
    wire repair_address_occupied;

    wire memory_write_enable;
    wire [ADDR_WIDTH-1:0] memory_write_address;
    wire [CODE_WIDTH-1:0] memory_write_codeword;

    // =================================================
    // OCCUPIED-ADDRESS VALIDATION
    //
    // FIFO entries occupy DEPTH positions beginning
    // at read_pointer, wrapping around at DEPTH.
    //
    // This function supports non-power-of-two depths.
    // =================================================

    function is_occupied_address;
        input [ADDR_WIDTH-1:0] requested_address;
        input [ADDR_WIDTH-1:0] current_read_pointer;
        input [OCC_WIDTH-1:0] current_occupancy;

        integer offset;
        integer candidate_address;
        integer requested_address_integer;

        begin
            is_occupied_address = 1'b0;
            requested_address_integer = requested_address;

            for (offset = 0; offset < DEPTH; offset = offset + 1) begin
                candidate_address =
                    (current_read_pointer + offset) % DEPTH;

                if ((offset < current_occupancy) &&
                    (candidate_address == requested_address_integer)) begin
                    is_occupied_address = 1'b1;
                end
            end
        end
    endfunction

    assign repair_address_occupied =
        is_occupied_address(
            repair_address,
            read_pointer,
            occupancy
        );

    // =================================================
    // NORMAL WRITE ECC ENCODER
    // =================================================

    secded_encoder #(
        .DATA_WIDTH(DATA_WIDTH),
        .CODE_WIDTH(CODE_WIDTH)
    ) ecc_encoder (
        .data_in(write_data),
        .codeword_out(encoded_codeword)
    );

    // =================================================
    // TRUSTED REPAIR ECC ENCODER
    //
    // Replacement data is encoded before being written
    // into the protected memory.
    // =================================================

    secded_encoder #(
        .DATA_WIDTH(DATA_WIDTH),
        .CODE_WIDTH(CODE_WIDTH)
    ) repair_encoder (
        .data_in(repair_data),
        .codeword_out(repair_encoded_codeword)
    );

    // =================================================
    // FIFO STATUS
    // =================================================

    assign full = (occupancy == DEPTH);

    assign empty = (occupancy == 0);

    assign almost_full =
        (occupancy >= almost_full_threshold);

    assign almost_empty =
        (occupancy <= almost_empty_threshold);

    // =================================================
    // NORMAL WRITE CONTROL
    // =================================================

    assign internal_write_accept =
        write_request && !full;

    assign write_accept = internal_write_accept;

    // =================================================
    // FAULT INJECTION VALIDATION
    // =================================================

    assign fault_targets_read_head =
        (fault_inject_address == read_pointer);

    assign internal_fault_accept =
        (fault_inject_valid === 1'b1) &&
        (fault_inject_address < DEPTH) &&
        (fault_inject_bit_index < CODE_WIDTH) &&
        !internal_write_accept &&
        !(read_request && fault_targets_read_head);

    assign fault_inject_accept = internal_fault_accept;

    assign memory_fault_enable = internal_fault_accept;

    // =================================================
    // TRUSTED REPAIR VALIDATION
    //
    // A repair is accepted only if:
    // 1. repair_valid is exactly logic 1.
    // 2. Reset is inactive.
    // 3. Address is inside the configured FIFO depth.
    // 4. Address identifies an occupied FIFO entry.
    // 5. No normal write is requested.
    // 6. No normal read is requested.
    // 7. No fault injection is requested.
    // =================================================

    assign internal_repair_request =
        (repair_valid === 1'b1);

    assign internal_repair_accept =
        internal_repair_request &&
        !reset &&
        (repair_address < DEPTH) &&
        repair_address_occupied &&
        !write_request &&
        !read_request &&
        !(fault_inject_valid === 1'b1);

    assign repair_accept = internal_repair_accept;

    // =================================================
    // PROTECTED MEMORY WRITE SELECTION
    //
    // Repair and normal writes share the existing
    // memory write interface.
    //
    // Repair cannot overlap a normal write or fault
    // injection because of the validation above.
    // =================================================

    assign memory_write_enable =
        internal_write_accept ||
        internal_repair_accept;

    assign memory_write_address =
        internal_repair_accept
        ? repair_address
        : write_pointer;

    assign memory_write_codeword =
        internal_repair_accept
        ? repair_encoded_codeword
        : encoded_codeword;

    // =================================================
    // ECC PROTECTED MEMORY
    // =================================================

    fifo_ecc_memory #(
        .DEPTH(DEPTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .CODE_WIDTH(CODE_WIDTH)
    ) protected_memory (
        .clk(clk),

        .write_enable(memory_write_enable),
        .write_address(memory_write_address),
        .write_codeword(memory_write_codeword),

        .read_address(read_pointer),
        .read_codeword(stored_codeword),

        .fault_inject_enable(memory_fault_enable),
        .fault_inject_address(fault_inject_address),
        .fault_inject_bit_index(fault_inject_bit_index)
    );

    // =================================================
    // ECC DECODER
    // =================================================

    secded_decoder #(
        .DATA_WIDTH(DATA_WIDTH),
        .CODE_WIDTH(CODE_WIDTH)
    ) ecc_decoder (
        .codeword_in(stored_codeword),

        .data_out(decoded_data),

        .corrected(decoder_corrected),
        .uncorrectable(decoder_uncorrectable),

        .syndrome(syndrome)
    );

    // =================================================
    // READ CONTROL
    // =================================================

    assign internal_read_valid =
        !empty && !decoder_uncorrectable;

    assign read_valid =
        internal_read_valid &&
        !(internal_fault_accept && fault_targets_read_head);

    assign internal_read_accept =
        read_request && read_valid;

    assign read_accept = internal_read_accept;

    assign read_data =
        read_valid
        ? decoded_data
        : {DATA_WIDTH{1'b0}};

    // =================================================
    // POINTER AND OCCUPANCY CONTROL
    //
    // Repair does not change FIFO pointers or occupancy.
    // =================================================

    always @(posedge clk) begin

        if (reset) begin

            write_pointer <= {ADDR_WIDTH{1'b0}};

            read_pointer <= {ADDR_WIDTH{1'b0}};

            occupancy <= {OCC_WIDTH{1'b0}};

        end

        else begin

            if (internal_write_accept) begin

                if (write_pointer == DEPTH - 1)
                    write_pointer <= {ADDR_WIDTH{1'b0}};

                else
                    write_pointer <= write_pointer + 1'b1;

            end

            if (internal_read_accept) begin

                if (read_pointer == DEPTH - 1)
                    read_pointer <= {ADDR_WIDTH{1'b0}};

                else
                    read_pointer <= read_pointer + 1'b1;

            end

            case ({
                internal_write_accept,
                internal_read_accept
            })

                2'b10: begin
                    if (occupancy < DEPTH)
                        occupancy <= occupancy + 1'b1;
                end

                2'b01: begin
                    if (occupancy > 0)
                        occupancy <= occupancy - 1'b1;
                end

                2'b11: begin
                    occupancy <= occupancy;
                end

                default: begin
                    occupancy <= occupancy;
                end

            endcase

        end

    end

    // =================================================
    // ERROR, REPAIR AND RECOVERY STATUS
    // =================================================

    always @(posedge clk) begin

        if (reset) begin

            overflow_pulse <= 1'b0;
            underflow_pulse <= 1'b0;

            corrected_error_pulse <= 1'b0;
            uncorrectable_error_pulse <= 1'b0;

            corrected_error_count <=
                {COUNTER_WIDTH{1'b0}};

            uncorrectable_error_count <=
                {COUNTER_WIDTH{1'b0}};

            injected_fault_count <=
                {COUNTER_WIDTH{1'b0}};

            repair_event_pulse <= 1'b0;
            repair_rejected_pulse <= 1'b0;

            repair_count <=
                {COUNTER_WIDTH{1'b0}};

            repair_rejected_count <=
                {COUNTER_WIDTH{1'b0}};

            recovery_event_pulse <= 1'b0;

            recovery_event_count <=
                {COUNTER_WIDTH{1'b0}};

        end

        else begin

            // Default pulse values

            overflow_pulse <= 1'b0;
            underflow_pulse <= 1'b0;

            corrected_error_pulse <= 1'b0;
            uncorrectable_error_pulse <= 1'b0;

            repair_event_pulse <= 1'b0;
            repair_rejected_pulse <= 1'b0;

            recovery_event_pulse <= 1'b0;

            // FIFO OVERFLOW

            if (write_request && full)
                overflow_pulse <= 1'b1;

            // FIFO UNDERFLOW

            if (read_request && empty)
                underflow_pulse <= 1'b1;

            // SUCCESSFULLY CORRECTED READ

            if (internal_read_accept && decoder_corrected) begin

                corrected_error_pulse <= 1'b1;

                corrected_error_count <=
                    corrected_error_count + 1'b1;

            end

            // BLOCKED UNCORRECTABLE READ

            if (read_request &&
                !empty &&
                decoder_uncorrectable) begin

                uncorrectable_error_pulse <= 1'b1;

                uncorrectable_error_count <=
                    uncorrectable_error_count + 1'b1;

            end

            // ACCEPTED FAULT INJECTION

            if (internal_fault_accept) begin

                injected_fault_count <=
                    injected_fault_count + 1'b1;

            end

            // SUCCESSFUL TRUSTED REPAIR

            if (internal_repair_accept) begin

                repair_event_pulse <= 1'b1;

                repair_count <=
                    repair_count + 1'b1;

            end

            // REJECTED TRUSTED REPAIR
            //
            // A held invalid request is counted once per
            // clock cycle until the requester withdraws it.

            if (internal_repair_request &&
                !internal_repair_accept) begin

                repair_rejected_pulse <= 1'b1;

                repair_rejected_count <=
                    repair_rejected_count + 1'b1;

            end

            // RECOVERY EVENTS
            //
            // Count either a successfully corrected read
            // or an accepted trusted repair.

            if ((internal_read_accept && decoder_corrected) ||
                internal_repair_accept) begin

                recovery_event_pulse <= 1'b1;

                recovery_event_count <=
                    recovery_event_count + 1'b1;

            end

        end

    end

endmodule
