`timescale 1ns / 1ns
// All game state is HDL. The SDL host supplies only buttons and VGA display.
module maze_game (
    input wire clk,
    input wire rst_n,
    input wire tick,
    input wire [3:0] nav_down,
    input wire [3:0] nav_press,
    input wire attack_down,
    input wire attack_press,
    input wire use_press,
    input wire bag_press,
    input wire [9:0] pix_x,
    input wire [9:0] pix_y,
    output reg [15:0] pixel,
    output wire [4:0] led
);
    localparam START = 0, INIT = 1, PLAY = 2, BAG = 3, WIN = 4, DEAD = 5;
    localparam [2:0] LAST_LEVEL = 4;
    reg [2:0] state;
    reg [2:0] level, unlocked;
    localparam integer CHESTS = 2;
    reg [1:0] direction;
    reg [31:0] coins, last_sale;
    reg [9:0] player_x, player_y;
    localparam [27:0] BASE_HP = 28'd5;
    reg [27:0] health;
    localparam [31:0] GOLD_PER_HP = 32'd500;
    wire [27:0] max_health = BASE_HP + (coins / GOLD_PER_HP);
    reg  [16:0] elapsed;
    reg [7:0] attack_cool, hurt_cool;
    // Advance five one-pixel steps in eight 100 Hz game ticks.
    reg [2:0] move_phase;
    reg [2:0] monster_step;
    reg [31:0] random_state;
    wire [6:0] percent = random_state[6:0];

    reg [4:0] item_owner[0:15];  // 0 absent; 1 backpack; box index + 2.
    reg item_known[0:15];
    reg [2:0] item_q[0:15], item_w[0:15], item_x[0:15], item_y[0:15];
    reg [1:0] item_h[0:15];
    reg [3:0] item_area[0:15];
    reg [9:0] box_x[0:5], box_y[0:5];
    reg [1:0] second_box_type, gen_box_type;
    reg box_active[0:5];
    reg [9:0] monster_x[0:3], monster_y[0:3];
    reg [2:0] monster_hp  [0:3];
    reg [7:0] monster_cool[0:3];
    reg [6:0] monster_wind[0:3];
    reg [1:0] monster_dir[0:3], recoil_dir[0:3];
    reg [4:0] monster_recoil[0:3];
    localparam [4:0] RECOIL_TICKS = 5'd16;

    reg [4:0] open_box;
    reg searching, waiting_for_space;
    reg [4:0] last_box;
    reg [3:0] search_id;
    reg [10:0] search_count, search_goal;
    reg [2:0] cursor_x, cursor_y;
    // The cursor can be on the chest (0) or backpack (1).
    reg cursor_panel, nav_panel;
    reg [2:0] cursor_max_x, cursor_max_y;
    integer hover_id, hover_owner;
    reg [2:0] nav_x, nav_y;
    reg [3:0] init_box;
    localparam [4:0] NO_BOX = 5'd31;
    localparam [1:0] ROLL_COUNT = 0, ROLL_QUALITY = 1, ROLL_SIZE = 2, PLACE_ITEM = 3;
    reg [1:0] gen_phase;
    reg [2:0] gen_count, gen_done, gen_quality;
    reg [3:0] gen_area;
    reg [2:0] gen_w;
    reg [1:0] gen_h;
    reg gen_large;
    reg [3:0] gen_record;
    reg [7:0] slash_time;
    reg [9:0] slash_x, slash_y;
    reg [1:0] slash_facing;

    integer slot, turn;
    wire stage = level >= 3;
    wire [1:0] monster_count = stage ? 2'd2 : 2'd1;
    integer sale;
    wire [32:0] coins_after_exit = {1'b0, coins} + {1'b0, sale[31:0]};
    integer near_box, chest_item;
    integer place_owner, place_w, place_h, place_cols, place_rows;
    reg [2:0] fit_x, fit_y;
    integer alloc_x, alloc_y, index;
    reg fit_found;
    reg [35:0] occupied, candidate;
    reg [19:0] exit_main;
    reg [5:0] nonempty_boxes;
    // Activate the portal when the player's center enters its 20-by-20 tile.
    wire at_exit = in_rect(
        player_x, player_y, exit_main[19:10] - 10, exit_main[9:0] - 10, 20, 20
    );

    `include "level_data.vh"

    `include "maze_rules.vh"

    // Read stable state, propose changes, then commit them in the clocked block.
    wire [2:0] next_phase;
    wire step_due;
    wire [9:0] next_x, next_y;
    player_step movement (
        .player_x(player_x),
        .player_y(player_y),
        .phase(move_phase),
        .held(nav_down),
        .next_phase(next_phase),
        .step_due(step_due),
        .next_x(next_x),
        .next_y(next_y)
    );

    // The chest controller samples these outputs on different clock cycles.
    wire [2:0] rolled_count, rolled_quality;
    wire [3:0] rolled_area;
    loot_roll rolls (
        .percent(percent),
        .chest_type(gen_box_type),
        .quality(gen_quality),
        .item_count(rolled_count),
        .next_quality(rolled_quality),
        .area(rolled_area)
    );

    // The view reads one record at a time, with no write access to the inventory.
    wire [3:0] view_index;
    wire [1:0] cache_region;
    wire [6:0] cache_item_id;
    inventory_view grid (
        .clk(clk),
        .rst_n(rst_n),
        .bag_open(state == BAG),
        .open_box(open_box),
        .pix_x(pix_x),
        .pix_y(pix_y),
        .cache_scan_item(view_index),
        .cache_owner(item_owner[view_index]),
        .cache_item_x(item_x[view_index]),
        .cache_item_y(item_y[view_index]),
        .cache_item_w(item_w[view_index]),
        .cache_item_h(item_h[view_index]),
        .cache_region(cache_region),
        .cache_item_id(cache_item_id)
    );

    wire world_active = (state == PLAY || state == BAG);
    wire leaving_run = state == PLAY && (use_press || at_exit);
    wire search_active = state == BAG && searching && !bag_press && !attack_press;
    wire sword_ready = state == PLAY && attack_down && attack_cool == 0;

    // Read the current inventory before deciding what can move.
    always @* begin
        // The first chest is always wooden. The second tier is set at level entry.
        if (init_box == 0) gen_box_type = 0;
        else gen_box_type = second_box_type;
        // Only items in the backpack count towards extraction.
        sale = 0;
        if (world_active)
            for (index = 0; index < 16; index = index + 1)
            if (item_owner[index] == 1)
                sale = sale + unit_price(item_q[index]) * item_area[index];
        exit_main = exit_pos(level, 0);
        nonempty_boxes = 0;
        chest_item = -1;
        for (index = 15; index >= 0; index = index - 1) begin
            if (item_owner[index] >= 2 && item_owner[index] <= 7)
                nonempty_boxes[item_owner[index]-2] = 1;
            if (open_box != NO_BOX && item_owner[index] == open_box + 2) chest_item = index;
        end
        // Check distance first, then reject a chest behind a wall.
        near_box = -1;
        if (state == PLAY && tick) begin
            for (index = 5; index >= 0; index = index - 1)
            if (box_active[index] && nonempty_boxes[index] && abs_i(
                    box_x[index] - player_x
                ) + abs_i(
                    box_y[index] - player_y
                ) <= 15)
                near_box = index;
            if (near_box >= 0 && !clear_line(
                    player_x, player_y, box_x[near_box], box_y[near_box]
                ))
                near_box = -1;
        end
        if (cursor_panel) begin
            hover_owner  = 1;
            cursor_max_x = 7;
            cursor_max_y = 3;
        end else begin
            cursor_max_x = 5;
            cursor_max_y = 5;
            if (open_box == NO_BOX) hover_owner = 0;
            else hover_owner = open_box + 2;
        end
        hover_id = -1;
        // Use the same half-open rectangle rule for a cursor and a portal.
        for (index = 0; index < 16; index = index + 1) begin
            if (hover_owner != 0 && item_owner[index] == hover_owner &&
                in_rect(cursor_x, cursor_y, item_x[index], item_y[index],
                        item_w[index], item_h[index]))
                hover_id = index;
        end

        // A horizontal move at the shared edge switches panels.
        nav_x = cursor_x;
        nav_y = cursor_y;
        nav_panel = cursor_panel;
        if (nav_press[0] && cursor_y > 0) nav_y = cursor_y - 1;
        if (nav_press[1] && cursor_y < cursor_max_y) nav_y = cursor_y + 1;
        if (nav_press[2]) begin
            if (cursor_x > 0) nav_x = cursor_x - 1;
            else if (cursor_panel == 1 && open_box != NO_BOX) begin
                nav_panel = 0;
                nav_x = 5;
            end
        end
        if (nav_press[3]) begin
            if (cursor_x < cursor_max_x) nav_x = cursor_x + 1;
            else if (cursor_panel == 0) begin
                nav_panel = 1;
                nav_x = 0;
                if (cursor_y > 3) nav_y = 3;
            end
        end

        // INIT fills a chest. BAG uses the same search to fill the backpack.
        place_owner = 0;
        place_w = 1;
        place_h = 1;
        place_cols = 6;
        place_rows = 6;
        if (state == INIT) begin
            place_owner = init_box + 2;
            place_w = gen_w;
            place_h = gen_h;
        end else if (state == BAG) begin
            place_owner = 1;
            place_cols = 8;
            place_rows = 4;
            place_w = item_w[search_id];
            place_h = item_h[search_id];
        end
        occupied = 0;
        fit_found = 0;
        fit_x = 0;
        fit_y = 0;
        candidate = 0;
        alloc_x = 0;
        alloc_y = 0;
        if ((state == INIT && gen_phase == PLACE_ITEM) || (state == BAG && waiting_for_space)) begin
            for (index = 0; index < 16; index = index + 1)
            if (item_owner[index] == place_owner)
                occupied = occupied | rect_mask(
                    item_w[index], item_h[index], item_x[index], item_y[index], place_cols
                );
            for (alloc_y = 0; alloc_y < 6; alloc_y = alloc_y + 1)
            for (alloc_x = 0; alloc_x < 8; alloc_x = alloc_x + 1) begin
                candidate = rect_mask(place_w, place_h, alloc_x, alloc_y, place_cols);
                // First fit wins. Check the edges before accepting a free mask.
                if (!fit_found && alloc_x + place_w <= place_cols &&
                    alloc_y + place_h <= place_rows && (candidate & occupied) == 0) begin
                    fit_found = 1;
                    fit_x = alloc_x[2:0];
                    fit_y = alloc_y[2:0];
                end
            end
        end
    end

    integer guard_distance, preferred_dir, trial_x, trial_y, try_dir;
    reg monster_moved;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= START;
            level <= 0;
            unlocked <= 0;
            coins <= 0;
            last_sale <= 0;
            player_x <= 30;
            player_y <= 30;
            health <= BASE_HP;
            direction <= 1;
            elapsed <= 0;
            attack_cool <= 0;
            hurt_cool <= 0;
            move_phase <= 0;
            monster_step <= 0;
            random_state <= 32'h330341ab;
            open_box <= NO_BOX;
            searching <= 0;
            waiting_for_space <= 0;
            last_box <= NO_BOX;
            search_id <= 0;
            search_count <= 0;
            search_goal <= 0;
            cursor_x <= 0;
            cursor_y <= 0;
            cursor_panel <= 1;
            init_box <= 0;
            gen_phase <= ROLL_COUNT;
            gen_count <= 0;
            gen_done <= 0;
            gen_quality <= 0;
            gen_area <= 1;
            gen_w <= 1;
            gen_h <= 1;
            gen_large <= 0;
            gen_record <= 0;
            slash_time <= 0;
            slash_x <= 0;
            slash_y <= 0;
            slash_facing <= 0;
            for (slot = 0; slot < 16; slot = slot + 1) begin
                item_owner[slot] <= 0;
                item_known[slot] <= 0;
                item_q[slot] <= 0;
                item_w[slot] <= 1;
                item_h[slot] <= 1;
                item_x[slot] <= 0;
                item_y[slot] <= 0;
                item_area[slot] <= 1;
            end
            for (slot = 0; slot < 6; slot = slot + 1) begin
                box_x[slot] <= 0;
                box_y[slot] <= 0;
                box_active[slot] <= 0;
            end
            second_box_type <= 0;
            for (slot = 0; slot < 4; slot = slot + 1) begin
                monster_x[slot] <= 0;
                monster_y[slot] <= 0;
                monster_hp[slot] <= 0;
                monster_cool[slot] <= 0;
                monster_wind[slot] <= 0;
                monster_dir[slot] <= 0;
                monster_recoil[slot] <= 0;
                recoil_dir[slot] <= 0;
            end
        end else begin
            random_state <= random_next(random_state);
            // Menu and inventory commands can last just one pixel clock.
            case (state)
                START: begin
                    if (nav_press[0]) level <= level == 0 ? unlocked : level - 1'b1;
                    if (nav_press[1]) level <= level == unlocked ? 0 : level + 1'b1;
                    if (use_press) begin
                        player_x <= 30;
                        player_y <= 30;
                        direction <= 1;
                        health <= max_health;
                        elapsed <= 0;
                        attack_cool <= 0;
                        hurt_cool <= 0;
                        move_phase <= 0;
                        monster_step <= 0;
                        state <= INIT;
                        init_box <= 0;
                        gen_phase <= ROLL_COUNT;
                        gen_record <= 0;
                        gen_large <= 0;
                        searching <= 0;
                        waiting_for_space <= 0;
                        last_box <= NO_BOX;
                        open_box <= NO_BOX;
                        for (slot = 0; slot < 16; slot = slot + 1) item_owner[slot] <= 0;
                        for (slot = 0; slot < 6; slot = slot + 1) begin
                            box_active[slot] <= slot < CHESTS;
                            if (slot < CHESTS) begin
                                {box_x[slot], box_y[slot]} <= box_pos(level, slot);
                            end
                        end
                        if (level == 4) second_box_type <= 3;
                        else if (level >= 2) second_box_type <= 2;
                        else second_box_type <= 1;
                        for (slot = 0; slot < 4; slot = slot + 1) begin
                            {monster_x[slot], monster_y[slot]} <= monster_pos(level, slot);
                            if (slot < monster_count)
                                monster_hp[slot] <= 3 + (random_state[8*slot+:8] % 3);
                            else monster_hp[slot] <= 0;
                            monster_cool[slot] <= 100 + slot * 7;
                            monster_wind[slot] <= 0;
                            monster_dir[slot] <= slot;
                            monster_recoil[slot] <= 0;
                            recoil_dir[slot] <= 0;
                        end
                    end
                end
                INIT:
                if (percent < 100) begin
                    case (gen_phase)
                        ROLL_COUNT: begin
                            gen_count <= rolled_count;
                            gen_done  <= 0;
                            gen_large <= 0;
                            gen_phase <= ROLL_QUALITY;
                        end
                        ROLL_QUALITY: begin
                            gen_quality <= rolled_quality;
                            gen_phase   <= ROLL_SIZE;
                        end
                        ROLL_SIZE: begin
                            if (rolled_area == 9 && gen_large) gen_phase <= ROLL_QUALITY;
                            else begin
                                gen_area <= rolled_area;
                                case (rolled_area)
                                    1: begin
                                        gen_w <= 1;
                                        gen_h <= 1;
                                    end
                                    2: begin
                                        gen_w <= 2;
                                        gen_h <= 1;
                                    end
                                    3: begin
                                        gen_w <= 3;
                                        gen_h <= 1;
                                    end
                                    4: begin
                                        gen_w <= 2;
                                        gen_h <= 2;
                                    end
                                    6: begin
                                        gen_w <= 3;
                                        gen_h <= 2;
                                    end
                                    9: begin
                                        gen_w <= 3;
                                        gen_h <= 3;
                                        gen_large <= 1;
                                    end
                                endcase
                                gen_phase <= PLACE_ITEM;
                            end
                        end
                        PLACE_ITEM: begin
                            if (fit_found) begin
                                item_owner[gen_record] <= init_box + 2;
                                item_known[gen_record] <= 0;
                                item_q[gen_record] <= gen_quality;
                                item_w[gen_record] <= gen_w;
                                item_h[gen_record] <= gen_h;
                                item_area[gen_record] <= gen_area;
                                item_x[gen_record] <= fit_x;
                                item_y[gen_record] <= fit_y;
                                gen_record <= gen_record + 1'b1;
                                gen_done <= gen_done + 1'b1;
                                if (gen_done + 1 < gen_count) gen_phase <= ROLL_QUALITY;
                                else if (init_box + 1 >= CHESTS) state <= PLAY;
                                else begin
                                    init_box  <= init_box + 1'b1;
                                    gen_phase <= ROLL_COUNT;
                                end
                            end else state <= START;
                        end
                        default: gen_phase <= ROLL_COUNT;
                    endcase
                end
                PLAY: begin
                    if (nav_down[0]) direction <= 0;
                    else if (nav_down[1]) direction <= 2;
                    else if (nav_down[2]) direction <= 3;
                    else if (nav_down[3]) direction <= 1;
                    if (tick && near_box < 0) last_box <= NO_BOX;
                    if (at_exit) begin
                        state <= WIN;
                        last_sale <= sale;
                        if (coins_after_exit[32]) coins <= 32'hffffffff;
                        else coins <= coins_after_exit[31:0];
                        if (level == unlocked && level < LAST_LEVEL) unlocked <= level + 1'b1;
                    end else if (use_press) begin
                        state <= START;
                    end else if (bag_press || (tick && near_box >= 0 && near_box != last_box)) begin
                        // A manual request takes priority over a chest in range.
                        state <= BAG;
                        if (bag_press) open_box <= NO_BOX;
                        else begin
                            open_box <= near_box[4:0];
                            last_box <= near_box[4:0];
                        end
                        searching <= 0;
                        waiting_for_space <= 0;
                        cursor_panel <= 1;
                        cursor_x <= 0;
                        cursor_y <= 0;
                    end
                end
                BAG: begin
                    if (nav_press != 0) begin
                        cursor_x <= nav_x;
                        cursor_y <= nav_y;
                        cursor_panel <= nav_panel;
                    end
                    if (bag_press || attack_press) begin
                        state <= PLAY;
                        searching <= 0;
                        waiting_for_space <= 0;
                        search_count <= 0;
                    end else if (waiting_for_space) begin
                        if (fit_found) begin
                            item_owner[search_id] <= 1;
                            item_x[search_id] <= fit_x;
                            item_y[search_id] <= fit_y;
                            waiting_for_space <= 0;
                        end else if (use_press && cursor_panel == 1 && hover_id >= 0) begin
                            item_owner[hover_id] <= 0;
                        end
                    end else if (!searching && chest_item >= 0) begin
                        search_id <= chest_item[3:0];
                        search_count <= 0;
                        if (item_known[chest_item]) waiting_for_space <= 1;
                        else begin
                            searching   <= 1;
                            search_goal <= search_ticks(chest_item[3:0]);
                        end
                    end else if (!searching && open_box != NO_BOX) begin
                        state <= PLAY;
                    end
                end
                WIN, DEAD: if (use_press) state <= START;
                default:   state <= START;
            endcase

            // World updates continue during both PLAY and BAG.
            if (tick) begin
                if (slash_time > 0) slash_time <= slash_time - 1'b1;
                if (world_active && !leaving_run) begin
                    if (elapsed < 131071) elapsed <= elapsed + 1'b1;
                    if (attack_cool > 0) attack_cool <= attack_cool - 1'b1;
                    if (hurt_cool > 0) hurt_cool <= hurt_cool - 1'b1;
                    if (search_active) begin
                        if (search_count + 1 >= search_goal) begin
                            item_known[search_id] <= 1;
                            searching <= 0;
                            waiting_for_space <= 1;
                        end else search_count <= search_count + 1'b1;
                    end
                    if (state == PLAY) begin

                        move_phase <= next_phase;
                        if (step_due && can_player_stand(next_x, next_y)) begin
                            player_x <= next_x;
                            player_y <= next_y;
                        end
                    end
                    monster_step <= monster_step == 4 ? 0 : monster_step + 1'b1;
                    for (slot = 0; slot < 4; slot = slot + 1)
                    if (monster_hp[slot] > 0) begin
                        if (monster_cool[slot] > 0)
                            monster_cool[slot] <= monster_cool[slot] - 1'b1;
                        guard_distance = abs_i(monster_x[slot] - player_x) +
                            abs_i(monster_y[slot] - player_y);
                        // A hit interrupts the wind-up. Test each recoil step against the wall.
                        if (monster_recoil[slot] > 0) begin
                            monster_recoil[slot] <= monster_recoil[slot] - 1'b1;
                            trial_x = monster_x[slot];
                            trial_y = monster_y[slot];
                            case (recoil_dir[slot])
                                0: trial_y = trial_y - 1;
                                1: trial_x = trial_x + 1;
                                2: trial_y = trial_y + 1;
                                3: trial_x = trial_x - 1;
                            endcase
                            if (can_stand(trial_x, trial_y)) begin
                                monster_x[slot] <= trial_x;
                                monster_y[slot] <= trial_y;
                            end
                        end else if (monster_wind[slot] > 0) begin
                            monster_wind[slot] <= monster_wind[slot] - 1'b1;
                            if (monster_wind[slot] == 1) begin
                                monster_cool[slot] <= MONSTER_RECOVERY_TICKS;
                                if (monster_in_range(slot[1:0]) && hurt_cool == 0 && clear_line(
                                        monster_x[slot], monster_y[slot], player_x, player_y
                                    )) begin
                                    hurt_cool <= 80;
                                    if (health <= stage + 1) begin
                                        health <= 0;
                                        state <= DEAD;
                                        searching <= 0;
                                    end else health <= health - stage - 1;
                                end
                            end
                        end else if (monster_in_range(slot[1:0]) && monster_cool[slot] == 0 && clear_line(
                                monster_x[slot], monster_y[slot], player_x, player_y
                            ))
                            monster_wind[slot] <= MONSTER_WIND_TICKS;
                        else if (monster_step == 4) begin
                            preferred_dir = monster_dir[slot];
                            if (guard_distance < 120) begin
                                if (abs_i(
                                        monster_x[slot] - player_x
                                    ) > abs_i(
                                        monster_y[slot] - player_y
                                    ))
                                    preferred_dir = monster_x[slot] > player_x ? 3 : 1;
                                else preferred_dir = monster_y[slot] > player_y ? 0 : 2;
                            end
                            monster_moved = 0;
                            for (turn = 0; turn < 4; turn = turn + 1) begin
                                try_dir = (preferred_dir + turn) % 4;
                                trial_x = monster_x[slot];
                                trial_y = monster_y[slot];
                                case (try_dir)
                                    0: trial_y = trial_y - 1;
                                    1: trial_x = trial_x + 1;
                                    2: trial_y = trial_y + 1;
                                    3: trial_x = trial_x - 1;
                                endcase
                                if (!monster_moved && guard_can_move(
                                        slot, trial_x, trial_y
                                    ) && (abs_i(
                                        trial_x - player_x
                                    ) >= 10 || abs_i(
                                        trial_y - player_y
                                    ) >= 10)) begin
                                    monster_x[slot]   <= trial_x;
                                    monster_y[slot]   <= trial_y;
                                    monster_dir[slot] <= try_dir;
                                    monster_moved = 1;
                                end
                            end
                        end
                    end
                    // Hit feedback takes priority over the monster's normal movement on this edge.
                    if (sword_ready) begin
                        attack_cool <= SWORD_INTERVAL_TICKS - 1;
                        slash_time <= 10;
                        slash_x <= player_x;
                        slash_y <= player_y;
                        slash_facing <= direction;
                        for (slot = 0; slot < 4; slot = slot + 1)
                        if (monster_hp[slot] > 0 && hit_monster(monster_x[slot], monster_y[slot])) begin
                            monster_hp[slot] <= monster_hp[slot] - 1'b1;
                            monster_x[slot] <= monster_x[slot];
                            monster_y[slot] <= monster_y[slot];
                            monster_recoil[slot] <= RECOIL_TICKS;
                            monster_wind[slot] <= 0;
                            trial_x = monster_x[slot] - player_x;
                            trial_y = monster_y[slot] - player_y;
                            if (trial_x == 0 && trial_y == 0) recoil_dir[slot] <= direction;
                            else if (abs_i(trial_x) >= abs_i(trial_y))
                                recoil_dir[slot] <= trial_x < 0 ? 3 : 1;
                            else recoil_dir[slot] <= trial_y < 0 ? 0 : 2;
                            // The old HP is still visible on this edge. One remaining HP means a kill.
                            if (monster_hp[slot] == 1) begin
                                box_active[2+slot] <= 1;
                                box_x[2+slot] <= monster_x[slot];
                                box_y[2+slot] <= monster_y[slot];
                                item_owner[8+slot] <= 4 + slot;
                                item_known[8+slot] <= 0;
                                item_q[8+slot] <= stage;
                                item_w[8+slot] <= 1;
                                item_h[8+slot] <= 1;
                                item_area[8+slot] <= 1;
                                item_x[8+slot] <= 0;
                                item_y[8+slot] <= 0;
                            end
                        end
                    end
                end
            end
        end
    end


    // Pixel helpers share the current state, and only draw_scene registers the output.
    `include "dungeon_art.vh"
    `include "knight.vh"
    `include "text_pixels.vh"
    `include "draw_scene.vh"
    // Each LED represents one remaining HP up to the five available LEDs.
    assign led = {health >= 5, health >= 4, health >= 3, health >= 2, health >= 1};
endmodule
