`timescale 1ns / 1ns
module chords_tb;
    reg clk = 0, rst_n = 0, tick = 0;
    reg [3:0] down = 0;
    wire [3:0] nav_down, nav_press;
    wire attack_down, attack_press, use_press, bag_press;
    chord_controls dut (.*);
    always #5 clk = ~clk;
    integer attacks = 0, uses = 0, bags = 0, moves = 0, i, before_moves;
    always @(posedge clk) begin
        if (attack_press) attacks = attacks + 1;
        if (use_press) uses = uses + 1;
        if (bag_press) bags = bags + 1;
        if (nav_press != 0) moves = moves + 1;
    end
    task step;
        begin
            @(negedge clk);
            tick = 1;
            @(negedge clk);
            tick = 0;
            repeat (2) @(negedge clk);
        end
    endtask
    task release_all;
        begin
            down = 0;
            repeat (3) step();
        end
    endtask
    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        // Staggered triples must not leak a walk, attack, or use event.
        down  = 1;
        step();
        down = 3;
        step();
        down = 7;
        step();
        if (bags != 1 || attacks != 0 || uses != 0 || moves != 0 || attack_down || nav_down != 0)
            $fatal(1, "triple priority");
        down = 3;
        repeat (12) step();
        down = 1;
        repeat (12) step();
        if (attacks != 0 || moves != 0 || bags != 1) $fatal(1, "release leaked prefix");
        release_all();
        down = 3;
        repeat (10) step();
        if (attacks != 1 || !attack_down || nav_down != 0) $fatal(1, "attack pair");
        repeat (120) step();
        if (attacks != 1 || !attack_down) $fatal(1, "held attack event repeat");
        release_all();
        down = 4;
        step();
        down = 12;
        repeat (10) step();
        if (uses != 1 || moves != 0 || nav_down != 0) $fatal(1, "use pair");
        repeat (100) step();
        if (uses != 1) $fatal(1, "use repeated while held");
        release_all();
        down = 3;
        step();
        down = 11;
        repeat (10) step();
        if (attack_down || attacks != 1 || bags != 1 || uses != 1 || moves != 0 || nav_down != 0)
            $fatal(1, "unassigned triple must stay inert");
        down = 3;
        repeat (10) step();
        if (attack_down || attacks != 1 || moves != 0)
            $fatal(1, "unassigned triple release leaked an action");
        release_all();
        // All four directions are one-hot, face-and-walk holds. Repeats aid inventory.
        for (i = 0; i < 4; i = i + 1) begin
            before_moves = moves;
            down = 1 << i;
            repeat (3) step();
            if (moves != before_moves) $fatal(1, "direction before 30ms");
            step();
            if (nav_down != (1 << i) || moves != before_moves + 1) $fatal(1, "direction %d", i);
            repeat (31) step();
            if (moves < before_moves + 2) $fatal(1, "cursor repeat");
            release_all();
        end
        // Sequential opposite taps, without overlap, do not form a chord.
        before_moves = moves;
        down = 1;
        repeat (12) step();
        release_all();
        down = 2;
        repeat (12) step();
        release_all();
        if (attacks != 1 || moves != before_moves + 2)
            $fatal(1, "separate directions became chord");
        down = 15;
        repeat (12) step();
        if (attacks != 1 || uses != 1 || bags != 1 || nav_down != 0)
            $fatal(1, "four keys must be inert");
        release_all();
        $display(
            "PASS chords_tb: 30ms directions, immediate complete triples, 80ms attack grace, staggered press/release, held attack, one-shot use, unassigned triple lockout, four directions, repeats and four-key lockout");
        $finish;
    end
    initial begin
        #1000000;
        $fatal(1, "chord timeout");
    end
endmodule
