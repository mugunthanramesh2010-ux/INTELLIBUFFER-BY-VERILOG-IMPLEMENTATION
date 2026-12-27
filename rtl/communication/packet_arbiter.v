`timescale 1ns/1ps

module packet_arbiter #(
    parameter PORTS = 4,
    parameter DATA_WIDTH = 32,
    parameter META_WIDTH = 8,
    parameter INDEX_WIDTH = 2
)(
    input  wire                         clk,
    input  wire                         rst_n,
    input  wire                         arb_mode,

    input  wire [PORTS-1:0]              channel_valid,
    output reg  [PORTS-1:0]              channel_ready,

    input  wire [PORTS*DATA_WIDTH-1:0]   channel_data,
    input  wire [PORTS*META_WIDTH-1:0]   channel_metadata,
    input  wire [PORTS-1:0]              channel_last,

    output wire                          m_valid,
    input  wire                          m_ready,
    output wire [DATA_WIDTH-1:0]         m_data,
    output wire [META_WIDTH-1:0]         m_metadata,
    output wire                          m_last,

    output wire                          packet_locked,
    output wire [INDEX_WIDTH-1:0]        selected_channel
);
    wire [PORTS-1:0] rr_grant;
    wire [PORTS-1:0] priority_grant;
    wire rr_grant_valid;
    wire priority_grant_valid;

    wire [INDEX_WIDTH-1:0] rr_grant_index;
    wire [INDEX_WIDTH-1:0] priority_grant_index;

    reg packet_lock_reg;
    reg [INDEX_WIDTH-1:0] locked_channel;

    reg [PORTS-1:0] selected_grant;
    reg selected_grant_valid;
    reg [INDEX_WIDTH-1:0] selected_index;

    wire transfer_accepted;
    wire rr_grant_accept;

    assign packet_locked = packet_lock_reg;

    // Advance round-robin priority only when the first beat
    // of a newly selected packet is accepted.
    assign transfer_accepted = m_valid && m_ready;

    assign rr_grant_accept =
        !packet_lock_reg &&
        !arb_mode &&
        transfer_accepted;

    round_robin_arbiter #(
        .PORTS(PORTS),
        .INDEX_WIDTH(INDEX_WIDTH)
    ) rr_arbiter (
        .clk(clk),
        .rst_n(rst_n),
        .request(channel_valid),
        .grant_accept(rr_grant_accept),
        .grant(rr_grant),
        .grant_valid(rr_grant_valid),
        .grant_index(rr_grant_index)
    );

    priority_arbiter #(
        .PORTS(PORTS),
        .INDEX_WIDTH(INDEX_WIDTH)
    ) fixed_arbiter (
        .request(channel_valid),
        .grant(priority_grant),
        .grant_valid(priority_grant_valid),
        .grant_index(priority_grant_index)
    );

    // Select either the locked channel or the active arbiter.
    always @* begin
        selected_grant       = {PORTS{1'b0}};
        selected_grant_valid = 1'b0;
        selected_index       = {INDEX_WIDTH{1'b0}};

        if (packet_lock_reg) begin
            selected_grant[locked_channel] = 1'b1;
            selected_grant_valid = 1'b1;
            selected_index = locked_channel;
        end
        else if (arb_mode) begin
            selected_grant       = priority_grant;
            selected_grant_valid = priority_grant_valid;
            selected_index       = priority_grant_index;
        end
        else begin
            selected_grant       = rr_grant;
            selected_grant_valid = rr_grant_valid;
            selected_index       = rr_grant_index;
        end
    end

    assign selected_channel = selected_index;

    // Multiplex the selected channel's complete stream beat.
    assign m_valid =
        selected_grant_valid &&
        selected_grant[selected_index] &&
        channel_valid[selected_index];

    assign m_data =
        channel_data[selected_index*DATA_WIDTH +: DATA_WIDTH];

    assign m_metadata =
        channel_metadata[selected_index*META_WIDTH +: META_WIDTH];

    assign m_last = channel_last[selected_index];

    // Only the selected channel receives ready.
    always @* begin
        channel_ready = {PORTS{1'b0}};

        if (selected_grant_valid && m_valid)
            channel_ready[selected_index] = m_ready;
    end

    // Packet ownership begins after an accepted non-EOP beat.
    // It ends only after an accepted EOP beat.
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            packet_lock_reg <= 1'b0;
            locked_channel  <= {INDEX_WIDTH{1'b0}};
        end
        else begin
            if (packet_lock_reg) begin
                if (transfer_accepted && m_last)
                    packet_lock_reg <= 1'b0;
            end
            else begin
                if (transfer_accepted && !m_last) begin
                    packet_lock_reg <= 1'b1;
                    locked_channel  <= selected_index;
                end
            end
        end
    end

endmodule
