`timescale 1ns / 1ns
module combat_trace;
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
        settle();
        rst_n = 1;
        settle();
        enter_level();
        dut.monster_x[0] = 52;
        dut.monster_y[0] = 30;
        dut.monster_hp[0] = 3;
        dut.monster_cool[0] = 250;
        attack_down = 1;
        $dumpfile("combat.vcd");
        $dumpvars(0, dut.attack_cool, dut.slash_time, attack_down);
        for (n = 0; n <= 50; n = n + 1) begin
            step();
            $display("%0d %0d %0d %0d %0d %0d", n, dut.attack_cool, dut.slash_time,
                     dut.monster_hp[0], dut.monster_recoil[0], dut.monster_x[0]);
            if (dut.monster_hp[0] !== (n < 50 ? 2 : 1)) $fatal(1, "swing interval");
            if (n <= 16 && dut.monster_x[0] !== 52 + n) $fatal(1, "recoil distance");
        end
        $finish;
    end
endmodule
