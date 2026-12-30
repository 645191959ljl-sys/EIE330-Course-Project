`timescale 1ns / 1ns
module sweep;
    reg [2:0] phase, quality;
    reg [3:0] held;
    reg [1:0] chest_type;
    reg [6:0] percent;
    wire [2:0] next_phase, item_count, next_quality;
    wire [3:0] area;
    wire [9:0] next_x, next_y;
    wire step_due;
    integer i, j, k;
    player_step movement (
        .player_x(10'd50),
        .player_y(10'd50),
        .*
    );
    loot_roll loot (.*);
    initial begin
        for (i = 0; i < 8; i = i + 1) begin
            for (j = 0; j < 16; j = j + 1) begin
                phase = i;
                held  = j;
                #1;
                $display("move %0d %0d %0d %0d %0d %0d", i, j, next_phase, step_due, next_x,
                         next_y);
            end
        end
        for (i = 0; i < 4; i = i + 1) begin
            for (j = 0; j < 5; j = j + 1) begin
                for (k = 0; k < 100; k = k + 1) begin
                    chest_type = i;
                    quality = j;
                    percent = k;
                    #1;
                    $display("loot %0d %0d %0d %0d %0d %0d", i, j, k, item_count, next_quality,
                             area);
                end
            end
        end
        $finish;
    end
endmodule
