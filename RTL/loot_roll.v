`timescale 1ns / 1ns
// INIT samples one output per phase. Values above 99 are rejected by the caller.
module loot_roll (
    input  wire [6:0] percent,
    input  wire [1:0] chest_type,
    input  wire [2:0] quality,
    output reg  [2:0] item_count,
    output reg  [2:0] next_quality,
    output reg  [3:0] area
);
    localparam WOOD  = 0, IRON = 1, GOLD = 2;
    localparam GREEN = 0, BLUE = 1, PURPLE = 2, ORANGE = 3, RED = 4;

    always @* begin
        if (percent < 20) item_count = 1;
        else if (percent < 70) item_count = 2;
        else item_count = 3;
    end
    // Thresholds are cumulative, in green to red order.
    always @* begin
        case (chest_type)
            WOOD: begin
                if (percent < 50) next_quality = GREEN;
                else if (percent < 80) next_quality = BLUE;
                else if (percent < 92) next_quality = PURPLE;
                else if (percent < 98) next_quality = ORANGE;
                else next_quality = RED;
            end
            IRON: begin
                if (percent < 35) next_quality = GREEN;
                else if (percent < 65) next_quality = BLUE;
                else if (percent < 83) next_quality = PURPLE;
                else if (percent < 95) next_quality = ORANGE;
                else next_quality = RED;
            end
            GOLD: begin
                if (percent < 20) next_quality = GREEN;
                else if (percent < 55) next_quality = BLUE;
                else if (percent < 78) next_quality = PURPLE;
                else if (percent < 92) next_quality = ORANGE;
                else next_quality = RED;
            end
            default: begin  // Final chest
                if (percent < 10) next_quality = GREEN;
                else if (percent < 25) next_quality = BLUE;
                else if (percent < 40) next_quality = PURPLE;
                else if (percent < 80) next_quality = ORANGE;
                else next_quality = RED;
            end
        endcase
    end

    // Larger items are possible only in the top two quality tiers.
    always @* begin
        if (quality < ORANGE) begin
            if (percent < 45) area = 1;
            else if (percent < 75) area = 2;
            else area = 3;
        end else if (quality == ORANGE) begin
            if (percent < 25) area = 1;
            else if (percent < 65) area = 2;
            else if (percent < 90) area = 4;
            else area = 6;
        end else begin
            if (percent < 25) area = 1;
            else if (percent < 50) area = 2;
            else if (percent < 70) area = 4;
            else if (percent < 90) area = 6;
            else area = 9;
        end
    end
endmodule
