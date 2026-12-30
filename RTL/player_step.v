`timescale 1ns / 1ns
// Propose one step. The game owns the position and can reject a blocked move.
module player_step (
    input wire [9:0] player_x,
    input wire [9:0] player_y,
    input wire [2:0] phase,
    input wire [3:0] held,
    output wire [2:0] next_phase,
    output wire step_due,
    output reg [9:0] next_x,
    output reg [9:0] next_y
);
    // Keeping the low bits carries the unused distance into the next tick.
    wire [3:0] total = {1'b0, phase} + 4'd5;
    assign next_phase = total[2:0];
    assign step_due   = total[3] && held != 0;

    always @* begin
        next_x = player_x;
        next_y = player_y;
        if (held[0]) next_y = player_y - 1'b1;
        else if (held[1]) next_y = player_y + 1'b1;
        else if (held[2]) next_x = player_x - 1'b1;
        else if (held[3]) next_x = player_x + 1'b1;
    end
endmodule
