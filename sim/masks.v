module masks;
    reg clk = 0, rst_n = 0, tick = 0;
    reg [3:0] down = 0;
    wire [3:0] nav_down, nav_press;
    wire attack_down, attack_press, use_press, bag_press;
    chord_controls dut (.*);
    always #5 clk = ~clk;
    integer i, j;
    reg [3:0] nav;
    integer fire, bag, uses;
    initial begin
        for (i = 1; i <= 15; i = i + 1) begin
            rst_n = 0;
            tick  = 0;
            repeat (2) @(negedge clk);
            rst_n = 1;
            down  = i;
            fire  = 0;
            bag   = 0;
            uses  = 0;
            for (j = 0; j < 10; j = j + 1) begin
                tick = 1;
                @(negedge clk);
                tick = 0;
                if (j == 3 && (i == 13 || i == 14)) begin
                    if (nav_press !== 8) $fatal;
                    $display("mask %d transient nav_press=%b", i, nav_press);
                end
                fire = fire + attack_press;
                bag  = bag + bag_press;
                uses = uses + use_press;
                @(negedge clk);
            end
            case (i)
                1: nav = 1;
                2: nav = 2;
                4, 5, 6: nav = 4;
                8, 9, 10: nav = 8;
                default: nav = 0;
            endcase
            $display("%04b nav=%04b attack=%0d bag=%0d use=%0d", i[3:0], nav_down, fire, bag, uses);
            if (nav_down !== nav || fire !== (i == 3) || bag !== (i == 7) || uses !== (i == 12))
                $fatal;
        end
        $finish;
    end
endmodule
