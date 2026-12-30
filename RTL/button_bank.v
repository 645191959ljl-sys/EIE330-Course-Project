`timescale 1ns / 1ns
module button_bank #(
    parameter integer STABLE_CYCLES = 500000,
    USE_ENABLE = 0
) (
    input wire clk,
    input wire rst_n,
    input wire [3:0] key_n,
    input wire sample_enable,
    output wire [3:0] down,
    output reg [3:0] press,
    output reg [3:0] release_pulse
);
    localparam integer CW = STABLE_CYCLES > 1 ? $clog2(STABLE_CYCLES) : 1;
    (* async_reg="true" *) reg [3:0] meta, sync;
    reg [3:0] stable;
    reg [CW-1:0] count[0:3];
    integer i;
    assign down = ~stable;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            meta <= 4'hf;
            sync <= 4'hf;
            stable <= 4'hf;
            press <= 0;
            release_pulse <= 0;
            for (i = 0; i < 4; i = i + 1) count[i] <= 0;
        end else begin
            meta <= key_n;
            sync <= meta;
            press <= 0;
            release_pulse <= 0;
            for (i = 0; i < 4; i = i + 1)
            if (!USE_ENABLE || sample_enable) begin
                if (sync[i] == stable[i]) count[i] <= 0;
                else if (count[i] == STABLE_CYCLES - 1) begin
                    count[i] <= 0;
                    stable[i] <= sync[i];
                    press[i] <= !sync[i];
                    release_pulse[i] <= sync[i];
                end else count[i] <= count[i] + 1'b1;
            end
        end
    end
endmodule
