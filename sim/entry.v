`timescale 1ns / 1ns
module entry;
    reg clk = 0, rst_n = 0, tick = 0;
    reg [3:0] nav_down = 0, nav_press = 0;
    reg attack_down = 0, attack_press = 0, use_press = 0, bag_press = 0;
    wire [15:0] pixel;
    wire [ 4:0] led;
    maze_game dut (
        .clk(clk),
        .rst_n(rst_n),
        .tick(tick),
        .nav_down(nav_down),
        .nav_press(nav_press),
        .attack_down(attack_down),
        .attack_press(attack_press),
        .use_press(use_press),
        .bag_press(bag_press),
        .pix_x(10'd0),
        .pix_y(10'd0),
        .pixel(pixel),
        .led(led)
    );
    always #5 clk = ~clk;
    task settle;
        begin
            repeat (4) @(negedge clk);
        end
    endtask
    task step;
        begin
            tick = 1;
            @(negedge clk);
            tick = 0;
            #1;
        end
    endtask
    task enter_level;
        integer n;
        begin
            use_press = 1;
            @(negedge clk);
            use_press = 0;
            n = 0;
            while (dut.state == dut.INIT && n < 2000) begin
                @(negedge clk);
                n = n + 1;
            end
            if (dut.state != dut.PLAY || dut.health != 5 + dut.coins / 500)
                $fatal(1, "direct entry at level %d", dut.level + 1);
        end
    endtask
    task go_back;
        begin
            @(negedge clk);
            use_press = 1;
            @(negedge clk);
            use_press = 0;
            settle();
        end
    endtask
    integer level, id, expected, n, routes, cells, cell_index, mask, read_count;
    reg [2047:0] routes_path;
    initial begin
        if (!$value$plusargs("routes=%s", routes_path))
            $fatal(1, "pass the generated route file with +routes=");
        routes = $fopen(routes_path, "r");
        if (!routes) $fatal(1, "cannot open route file");
        settle();
        rst_n = 1;
        settle();
        if (dut.state != dut.START || dut.unlocked != 0) $fatal(1, "start");
        for (level = 0; level < 5; level = level + 1) begin
            if (level != 0) begin
                nav_press = 2;
                @(negedge clk);
                nav_press = 0;
            end
            if (dut.level != level) $fatal(1, "normal menu navigation");
            enter_level();
            if (!dut.box_active[0] || !dut.box_active[1] || dut.box_active[2])
                $fatal(1, "two starting chests");
            expected = level < 3 ? 1 : 2;
            for (id = 0; id < 4; id = id + 1) begin
                if (id < expected) begin
                    if (dut.monster_hp[id] < 3 || dut.monster_hp[id] > 5)
                        $fatal(1, "monster HP range");
                end else if (dut.monster_hp[id] != 0) $fatal(1, "unexpected monster");
            end
            read_count = $fscanf(routes, "%d", cells);
            if (read_count != 1 || cells < 32 || cells > 46) $fatal(1, "route header");
            for (cell_index = 0; cell_index < cells; cell_index = cell_index + 1) begin
                read_count = $fscanf(routes, "%d", mask);
                if (read_count != 1 || (mask != 1 && mask != 2 && mask != 4 && mask != 8))
                    $fatal(1, "route direction");
                nav_down = mask;
                repeat (32) begin
                    step();
                    if(cell_index==cells-1 && dut.elapsed>=32*cells-18 && dut.state==dut.PLAY)
                        $display(
                            "L%0d t=%0d xy=%0d,%0d at_exit=%b",
                            level + 1,
                            dut.elapsed,
                            dut.player_x,
                            dut.player_y,
                            dut.at_exit
                        );
                end
                if (dut.health != 5 || (cell_index < cells - 1 && dut.state != dut.PLAY))
                    $fatal(1, "main route requires loot or combat on level %d", level + 1);
            end
            nav_down = 0;
            if (dut.state != dut.WIN || !dut.at_exit || dut.unlocked != (level < 4 ? level + 1 : 4))
                $fatal(1, "walking into the exit must automatically clear level %d", level + 1);
            if (dut.elapsed <= 32 * (cells - 1) || dut.elapsed > 32 * cells)
                $fatal(1, "automatic extraction timing at level %d", level + 1);
            $display(
                "PASS level %0d automatic extraction: %0d game ticks, no attacks or chest stops",
                level + 1, dut.elapsed);
            if (dut.elapsed != (level == 3 ? 1138 : 32 * cells - 16)) $fatal(1, "entry timing");
            go_back();
        end
        $fclose(routes);
        nav_press = 2;
        @(negedge clk);
        nav_press = 0;
        if (dut.level != 0) $fatal(1, "level wraps inside five");
        enter_level();
        nav_down = 4'b0100;
        repeat (20) step();
        nav_down = 0;
        if (dut.player_x != 25) $fatal(1, "wall must block player");
        nav_down = 4'b1000;
        repeat (8) step();
        nav_down = 4'b0010;
        repeat (128) step();
        nav_down = 4'b1000;
        n = 0;
        while (dut.state == dut.PLAY && n < 130) begin
            step();
            n = n + 1;
        end
        nav_down = 0;
        if (dut.state != dut.BAG || dut.open_box != 0) $fatal(1, "side chest opens on approach");
        n = 0;
        while (dut.state == dut.BAG && n < 6000) begin
            step();
            n = n + 1;
        end
        if (dut.state != dut.PLAY || dut.item_owner[0] != 1 || !dut.item_known[0])
            $fatal(1, "side chest auto pickup and return");
        if (dut.nonempty_boxes[0]) $fatal(1, "empty chest should no longer render or reopen");
        @(negedge clk);
        // First hallway offers a clear 180-degree firing lane.
        dut.player_x = 30;
        dut.player_y = 30;
        dut.direction = 1;
        dut.monster_x[0] = 52;
        dut.monster_y[0] = 30;
        dut.monster_hp[0] = 3;
        dut.monster_cool[0] = 250;
        dut.monster_wind[0] = 0;
        dut.monster_x[1] = 30;
        dut.monster_y[1] = 50;
        dut.monster_hp[1] = 4;
        dut.monster_cool[1] = 250;
        attack_down = 1;
        step();
        if(dut.monster_hp[0]!=2||dut.monster_hp[1]!=3||
    dut.monster_recoil[0]!=16||dut.monster_x[0]!=52)
            $fatal(1, "fixed 1 damage and half-circle feedback");
        repeat (16) step();
        if (dut.monster_x[0] != 68 || dut.monster_recoil[0] != 0) $fatal(1, "clear lane knockback");
        repeat (33) step();
        if (dut.monster_hp[0] != 2) $fatal(1, "sword repeated before tick 50");
        step();
        if (dut.monster_hp[0] != 1) $fatal(1, "sword cooldown did not end at 50 ticks");
        attack_down = 0;
        // A wall ahead stops knockback even if the hit landed before reaching the wall.
        @(negedge clk);
        dut.player_x = 247;
        dut.player_y = 30;
        dut.direction = 0;
        dut.monster_x[0] = 247;
        dut.monster_y[0] = 27;
        dut.monster_hp[0] = 3;
        dut.attack_cool = 0;
        attack_down = 1;
        step();
        attack_down = 0;
        repeat (16) step();
        if (dut.monster_y[0] != 25 || dut.monster_hp[0] != 2) $fatal(1, "recoil must stop at wall");
        // Killing a monster yields one loot entry, and the base sword stays available on retry.
        @(negedge clk);
        dut.monster_hp[0] = 1;
        dut.attack_cool = 0;
        attack_down = 1;
        step();
        attack_down = 0;
        if (dut.monster_hp[0] != 0 || !dut.box_active[2] || dut.item_owner[8] != 4)
            $fatal(1, "kill and drop");
        dut.health = 1;
        dut.hurt_cool = 0;
        dut.monster_wind[1] = 1;
        dut.monster_recoil[1] = 0;
        dut.monster_x[1] = dut.player_x + 10;
        dut.monster_y[1] = dut.player_y;
        step();
        if (dut.state != dut.DEAD || dut.health != 0) $fatal(1, "death");
        go_back();
        enter_level();
        dut.monster_x[0] = 50;
        dut.monster_y[0] = 30;
        dut.monster_hp[0] = 3;
        dut.monster_cool[0] = 200;
        attack_down = 1;
        step();
        if (dut.monster_hp[0] != 2) $fatal(1, "iron sword available on retry");
        // A+D from PLAY must abandon unbanked loot without unlocking levels.
        @(negedge clk);
        attack_down = 0;
        dut.item_owner[15] = 1;
        dut.item_q[15] = 2;
        dut.item_area[15] = 1;
        use_press = 1;
        @(negedge clk);
        use_press = 0;
        if (dut.state != dut.START || dut.coins != 0) $fatal(1, "abandon must not bank loot");
        // Bank 450, then 50, then 1000 to check the cumulative threshold.
        enter_level();
        dut.item_owner[15] = 1;
        dut.item_q[15] = 3;
        dut.item_area[15] = 1;
        dut.item_owner[14] = 1;
        dut.item_q[14] = 2;
        dut.item_area[14] = 3;
        dut.player_x = dut.exit_main[19:10];
        dut.player_y = dut.exit_main[9:0];
        @(negedge clk);
        if (dut.state != dut.WIN || dut.coins != 450 || dut.last_sale != 450 || dut.max_health != 5)
            $fatal(1, "450 banked gold is below the first upgrade");
        go_back();
        enter_level();
        if (dut.health != 5 || dut.item_owner[15] != 0)
            $fatal(1, "450 banked gold keeps starting HP at five");
        dut.item_owner[15] = 1;
        dut.item_q[15] = 1;
        dut.item_area[15] = 1;
        dut.player_x = dut.exit_main[19:10];
        dut.player_y = dut.exit_main[9:0];
        @(negedge clk);
        if (dut.state != dut.WIN || dut.coins != 500 || dut.last_sale != 50 || dut.max_health != 6)
            $fatal(1, "separate payouts must cross the 500-gold threshold");
        go_back();
        enter_level();
        if (dut.health != 6) $fatal(1, "500 banked gold adds one maximum HP");
        dut.item_owner[15] = 1;
        dut.item_q[15] = 4;
        dut.item_area[15] = 2;
        dut.player_x = dut.exit_main[19:10];
        dut.player_y = dut.exit_main[9:0];
        @(negedge clk);
        if (dut.state != dut.WIN || dut.coins != 1500 || dut.last_sale != 1000)
            $fatal(1, "multi-upgrade gold settlement");
        go_back();
        enter_level();
        if (dut.health != 8 || dut.max_health != 8)
            $fatal(1, "1500 banked gold adds three maximum HP");
        $display(
            "PASS dungeon_tb award: abandon, extraction bank, 500-gold threshold and cumulative HP");
        $display(
            "PASS dungeon_tb: five levels, movement, automatic loot, random 3-5 HP, half-circle, 1 damage, tick 50, recoil, wall, drop, retry");
        $finish;
    end
    initial begin
        #1000000;
        $fatal(1, "timeout");
    end
endmodule
