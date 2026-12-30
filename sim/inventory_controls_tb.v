`timescale 1ns / 1ns
module inventory_controls_tb;
    reg clk = 0, rst_n = 0, tick = 0;
    reg [3:0] nav_down = 0, nav_press = 0;
    reg attack_down = 0, attack_press = 0, use_press = 0, bag_press = 0;
    reg [9:0] pix_x = 0, pix_y = 0;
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
        .pix_x(pix_x),
        .pix_y(pix_y),
        .pixel(pixel),
        .led(led)
    );
    always #5 clk = ~clk;
    integer i;
    task settle;
        begin
            repeat (5) @(negedge clk);
        end
    endtask
    task use_key;
        begin
            use_press = 1;
            @(negedge clk);
            use_press = 0;
            settle();
        end
    endtask
    task bag_key;
        begin
            bag_press = 1;
            @(negedge clk);
            bag_press = 0;
            settle();
        end
    endtask
    task step;
        begin
            tick = 1;
            @(negedge clk);
            tick = 0;
            settle();
        end
    endtask
    task item;
        input integer id, owner, w, h, x, y, known;
        begin
            dut.item_owner[id] = owner;
            dut.item_w[id] = w;
            dut.item_h[id] = h;
            dut.item_x[id] = x;
            dut.item_y[id] = y;
            dut.item_known[id] = known;
            dut.item_q[id] = 0;
            dut.item_area[id] = w * h;
        end
    endtask
    task expect_color;
        input [9:0] x, y;
        input [15:0] expected;
        begin
            pix_x = x;
            pix_y = y;
            @(negedge clk);
            if (pixel !== expected)
                $fatal(1, "inventory color at (%0d,%0d): %h, expected %h", x, y, pixel, expected);
        end
    endtask
    initial begin
        settle();
        rst_n = 1;
        settle();
        item(0, 2, 2, 1, 0, 0, 0);
        for (i = 1; i <= 8; i = i + 1) item(i, 1, 2, 2, ((i - 1) % 4) * 2, ((i - 1) / 4) * 2, 1);
        dut.state = 3;
        dut.open_box = 0;
        dut.cursor_panel = 1;
        settle();
        if (!dut.searching || dut.search_goal != 60) $fatal(1, "automatic timed search");
        // On a 2x2 item, all four interiors keep the rarity color.
        // Both internal grid lines remain visible, including the second pixel.
        repeat (250) @(negedge clk);
        expect_color(318, 126, dut.quality_color(0));
        expect_color(354, 126, dut.quality_color(0));
        expect_color(318, 162, dut.quality_color(0));
        expect_color(354, 162, dut.quality_color(0));
        expect_color(336, 126, 16'h634c);
        expect_color(337, 126, 16'h634c);
        expect_color(318, 144, 16'h634c);
        expect_color(318, 145, 16'h634c);
        expect_color(64, 126, 16'h634c);
        use_key();
        if (dut.item_owner[1] != 1) $fatal(1, "discard allowed before space is needed");
        repeat (15) step();
        bag_key();
        if (dut.state != 2 || dut.searching || dut.search_count != 0 || dut.item_known[0])
            $fatal(1, "interrupted search");
        dut.state = 3;
        settle();
        if (!dut.searching || dut.search_count != 0) $fatal(1, "search did not restart");
        repeat (60) step();
        if (!dut.waiting_for_space || dut.fit_found || !dut.item_known[0] || dut.item_owner[0] != 2)
            $fatal(1, "full bag must leave loot in chest");
        dut.cursor_panel = 0;
        settle();
        use_key();
        if (dut.item_owner[0] != 2) $fatal(1, "discard removed pending chest item");
        dut.cursor_panel = 1;
        dut.cursor_x = 3;
        dut.cursor_y = 0;
        settle();
        use_key();
        if(dut.item_owner[2]!=0||dut.item_owner[0]!=1||dut.item_x[0]!=2||dut.item_y[0]!=0||dut.state!=2)
            $fatal(
                1, "discard must remove only highlighted item, retry first fit and return to maze"
            );
        bag_key();
        dut.cursor_panel = 1;
        dut.cursor_x = 0;
        dut.cursor_y = 0;
        settle();
        use_key();
        if (dut.item_owner[1] != 1) $fatal(1, "discard allowed without blocked loot");
        $display(
            "PASS inventory_controls_tb: timed auto search/restart, full-bag wait, guarded discard, auto retry, placement and visible grid lines");
        $finish;
    end
    initial begin
        #1000000;
        $fatal(1, "inventory controls timeout");
    end
endmodule
