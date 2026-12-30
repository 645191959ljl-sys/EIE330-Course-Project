`timescale 1ns / 1ns
// Four debounced board inputs: bit 0 W/up, 1 S/down, 2 A/left, 3 D/right.
// Directions wait 30ms. W+S waits up to 80ms for a possible third key.
module chord_controls #(
    parameter integer WINDOW_TICKS = 8,
    NAV_TICKS = 3
) (
    input wire clk,
    input wire rst_n,
    input wire tick,
    input wire [3:0] down,
    output reg [3:0] nav_down,
    output reg [3:0] nav_press,
    output wire attack_down,
    output reg attack_press,
    output reg use_press,
    output reg bag_press
);
    localparam [2:0] IDLE = 0, COLLECT = 1, NAV = 2, ATTACK = 3, LOCKED = 4;
    localparam [3:0] BAG_KEYS = 4'b0111;
    localparam [3:0] ATTACK_KEYS = 4'b0011;
    localparam [3:0] USE_KEYS = 4'b1100;
    localparam [3:0] RESERVED_KEYS = 4'b1011;
    localparam [3:0] ALL_KEYS = 4'b1111;

    reg [2:0] mode;
    reg [3:0] candidate, held_mask, previous, preferred;
    reg [7:0] age, repeat_count;
    wire opposite_pair = (down[0] && down[1]) || (down[2] && down[3]);
    wire [3:0] added = down & ~previous;
    function [2:0] bits;
        input [3:0] keys;
        begin
            bits = {2'b0, keys[0]} + keys[1] + keys[2] + keys[3];
        end
    endfunction

    function [3:0] choose_direction;
        input [3:0] keys;
        begin
            if (keys[3]) choose_direction = 4'b1000;
            else if (keys[2]) choose_direction = 4'b0100;
            else if (keys[1]) choose_direction = 4'b0010;
            else if (keys[0]) choose_direction = 4'b0001;
            else choose_direction = 4'b0000;
        end
    endfunction

    reg [3:0] choice, nav_choice;
    reg ready;
    always @* begin
        // Keep the largest chord seen while the key window is open.
        if (down != 0 && bits(down) >= bits(candidate)) choice = down;
        else choice = candidate;

        if ((choice & preferred) != 0) nav_choice = preferred;
        else nav_choice = choose_direction(choice);

        // A complete chord acts immediately. W+S still allows a third key to join.
        case (down)
            BAG_KEYS, RESERVED_KEYS, USE_KEYS, ALL_KEYS: ready = 1;
            default: begin
                if (choice == ATTACK_KEYS) ready = age >= WINDOW_TICKS;
                else ready = age >= NAV_TICKS;
            end
        endcase
    end

    assign attack_down = mode == ATTACK && down == ATTACK_KEYS;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mode <= IDLE;
            candidate <= 0;
            held_mask <= 0;
            previous <= 0;
            preferred <= 0;
            age <= 0;
            repeat_count <= 0;
            nav_down <= 0;
            nav_press <= 0;
            attack_press <= 0;
            use_press <= 0;
            bag_press <= 0;
        end else begin
            nav_press <= 0;
            attack_press <= 0;
            use_press <= 0;
            bag_press <= 0;
            // Stop walking as soon as an opposite-direction pair starts forming.
            if ((nav_down & down) == 0 || opposite_pair) nav_down <= 0;
            if (tick) begin
                previous <= down;
                if (added != 0) preferred <= choose_direction(added);
                case (mode)
                    IDLE: begin
                        nav_down <= 0;
                        if (down != 0) begin
                            mode <= COLLECT;
                            candidate <= down;
                            age <= 1;
                            preferred <= choose_direction(down);
                        end
                    end
                    COLLECT: begin
                        nav_down  <= 0;
                        candidate <= choice;
                        if (ready) begin
                            held_mask <= choice;
                            repeat_count <= 0;
                            case (choice)
                                BAG_KEYS: begin
                                    mode <= LOCKED;
                                    bag_press <= 1;
                                end
                                ATTACK_KEYS: begin
                                    mode <= ATTACK;
                                    attack_press <= 1;
                                end
                                USE_KEYS: begin
                                    mode <= LOCKED;
                                    use_press <= 1;
                                end
                                RESERVED_KEYS, ALL_KEYS: mode <= LOCKED;
                                default: begin
                                    mode <= NAV;
                                    nav_down <= nav_choice;
                                    nav_press <= nav_choice;
                                end
                            endcase
                        end else age <= age + 1'b1;
                    end
                    NAV: begin
                        // A changed mask needs one more sample in COLLECT before it can open the bag.
                        if (down == 0) begin
                            mode <= IDLE;
                            nav_down <= 0;
                        end else if (down != held_mask) begin
                            mode <= COLLECT;
                            candidate <= down;
                            age <= 1;
                            nav_down <= 0;
                        end else if (repeat_count >= 29) begin
                            nav_press <= nav_down;
                            repeat_count <= 20;
                        end else repeat_count <= repeat_count + 1'b1;
                    end
                    default: begin
                        nav_down <= 0;
                        // No pair or single-key action may leak out while a chord is released.
                        if (down == 0) mode <= IDLE;
                    end
                endcase
            end
        end
    end
endmodule
