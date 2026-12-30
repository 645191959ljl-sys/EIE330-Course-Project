// Pricing, search times, wall tests and sword geometry.
function [31:0] random_next;
    input [31:0] seed;
    reg [31:0] v;
    begin
        v = seed ^ (seed << 13);
        v = v ^ (v >> 17);
        random_next = v ^ (v << 5);
    end
endfunction
function integer abs_i;
    input integer v;
    begin
        if (v < 0) abs_i = -v;
        else abs_i = v;
    end
endfunction
function integer unit_price;
    input integer q;
    begin
        case (q)
            0: unit_price = 20;
            1: unit_price = 50;
            2: unit_price = 100;
            3: unit_price = 150;
            default: unit_price = 500;
        endcase
    end
endfunction
function integer search_ticks;
    input [3:0] id;
    begin
        case (item_q[id])
            0: search_ticks = 30 * item_area[id];
            1: search_ticks = 50 * item_area[id];
            2: search_ticks = 100 * item_area[id];
            3: search_ticks = 150 * item_area[id];
            default: search_ticks = 200 * item_area[id];
        endcase
    end
endfunction
function [15:0] quality_color;
    input integer q;
    begin
        case (q)
            0: quality_color = 16'h5e6d;
            1: quality_color = 16'h4d9f;
            2: quality_color = 16'hbb1e;
            3: quality_color = 16'hfd46;
            default: quality_color = 16'hfaac;
        endcase
    end
endfunction
function can_stand;
    input integer xx, yy;
    begin
        can_stand = !wall(level, (xx - 5) / 20, (yy - 5) / 20) &&
            !wall(level, (xx + 5) / 20, (yy - 5) / 20) &&
            !wall(level, (xx - 5) / 20, (yy + 5) / 20) &&
            !wall(level, (xx + 5) / 20, (yy + 5) / 20) && xx >= 5 && yy >= 5;
    end
endfunction
function can_player_stand;
    input integer xx, yy;
    integer k;
    begin
        can_player_stand = can_stand(xx, yy);
        for (k = 0; k < 4; k = k + 1)
        if (monster_hp[k] > 0 && abs_i(
                xx - monster_x[k]
            ) < 10 && abs_i(
                yy - monster_y[k]
            ) < 10)
            can_player_stand = 0;
    end
endfunction
// Patrol no more than one tile away from the branch spawn.
function guard_can_move;
    input integer id, xx, yy;
    reg [19:0] home;
    begin
        home = monster_pos(level, id);
        guard_can_move = can_stand(xx, yy) &&
            abs_i(xx - home[19:10]) + abs_i(yy - home[9:0]) <= 20;
    end
endfunction
function clear_line;
    input integer ax, ay, bx, by;
    integer n, xx, yy;
    begin
        clear_line = 1;
        for (n = 1; n < 8; n = n + 1) begin
            xx = ax + (bx - ax) * n / 8;
            yy = ay + (by - ay) * n / 8;
            if (wall(level, xx / 20, yy / 20)) clear_line = 0;
        end
    end
endfunction
localparam integer MONSTER_REACH = 20, SWORD_REACH = MONSTER_REACH + 20;
// Game ticks are 10 ms. The readiness tick is counted before the next wind-up.
localparam integer SWORD_INTERVAL_TICKS = 50, MONSTER_INTERVAL_TICKS = 300;
localparam integer MONSTER_WIND_TICKS = 70;
localparam integer MONSTER_RECOVERY_TICKS = MONSTER_INTERVAL_TICKS - MONSTER_WIND_TICKS - 1;
// Include targets on the diameter, so a swing covers the full front half.
function sword_sector;
    input integer dx, dy;
    input [1:0] facing;
    input integer inner_radius;
    integer ax, ay;
    reg front;
    reg [12:0] distance2;
    begin
        case (facing)
            0: front = dy <= 0;
            1: front = dx >= 0;
            2: front = dy >= 0;
            default: front = dx <= 0;
        endcase
        ax = abs_i(dx);
        ay = abs_i(dy);
        sword_sector = 0;
        if (front && ax <= SWORD_REACH && ay <= SWORD_REACH) begin
            distance2 = ax[5:0] * ax[5:0] + ay[5:0] * ay[5:0];
            sword_sector = distance2 >= inner_radius * inner_radius &&
                           distance2 <= SWORD_REACH * SWORD_REACH;
        end
    end
endfunction
function hit_monster;
    input integer target_x, target_y;
    begin
        hit_monster = sword_sector(target_x - player_x, target_y - player_y, direction, 0);
        if (hit_monster)
            hit_monster = clear_line(player_x, player_y, target_x, target_y);
    end
endfunction
function monster_in_range;
    input [1:0] id;
    integer dx, dy;
    begin
        dx = monster_x[id] - player_x;
        dy = monster_y[id] - player_y;
        monster_in_range = dx * dx + dy * dy <= MONSTER_REACH * MONSTER_REACH;
    end
endfunction
function wind_outline;
    input integer x, y, mx, my;
    integer dx, dy;
    reg [9:0] distance2;
    begin
        dx = abs_i(x - mx);
        dy = abs_i(y - my);
        wind_outline = 0;
        if (dx <= MONSTER_REACH && dy <= MONSTER_REACH) begin
            distance2 = dx[4:0] * dx[4:0] + dy[4:0] * dy[4:0];
            wind_outline=distance2>=18*18&&distance2<=MONSTER_REACH*MONSTER_REACH;
        end
    end
endfunction
// One bit represents one storage cell. Item widths and heights are 1 to 3.
function [35:0] rect_mask;
    input integer w, h, x, y, stride;
    reg [35:0] row_bits;
    integer first_cell;
    begin
        case (w)
            1: row_bits = 36'b001;
            2: row_bits = 36'b011;
            3: row_bits = 36'b111;
            default: row_bits = 0;
        endcase
        first_cell = y * stride + x;
        rect_mask  = 0;
        if (h >= 1) rect_mask = row_bits << first_cell;
        if (h >= 2) rect_mask = rect_mask | (row_bits << (first_cell + stride));
        if (h >= 3) rect_mask = rect_mask | (row_bits << (first_cell + 2 * stride));
    end
endfunction

function in_rect;
    input integer x, y, ox, oy, w, h;
    begin
        in_rect = x >= ox && x < ox + w && y >= oy && y < oy + h;
    end
endfunction
