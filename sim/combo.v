module combo;
    reg clk = 0, rst_n = 0, tick = 0;
    reg [3:0] down = 0;
    wire [3:0] nav_down, nav_press;
    wire attack_down, attack_press, use_press, bag_press;
    chord_controls dut (.*);
    always #5 clk = ~clk;
    task sample (input [3:0] d);
        begin
            @(negedge clk);
            down = d;
            tick = 1;
            @(negedge clk);
            tick = 0;
            $display("%b %d %b %b %b", down, dut.mode, nav_down, attack_press, bag_press);
        end
    endtask
    initial begin
        $dumpfile("combo.vcd");
        $dumpvars(0, combo);
        repeat (3) @(negedge clk);
        rst_n = 1;
        repeat (4) sample (5);
        if (nav_down !== 4) $fatal;
        sample (7);
        sample (7);
        if (!bag_press) $fatal;
        sample (3);
        sample (1);
        sample (0);
        sample (1);
        sample (5);
        sample (7);
        if (!bag_press || attack_press || nav_down) $fatal;
        sample (0);
        repeat (9) sample (3);
        if (!attack_press) $fatal;
        sample (7);
        if (bag_press) $fatal;
        sample (0);
        sample (1);
        sample (3);
        sample (7);
        if (!bag_press) $fatal;
        sample (0);
        $finish;
    end
endmodule
