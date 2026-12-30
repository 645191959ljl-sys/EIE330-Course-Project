`timescale 1ns / 1ns
module timebase_tb;
    reg clk = 0, rst_n = 1;
    reg [ 3:0] key_n = 15;
    reg [31:0] preview_ticks = 0;
    wire hs_a, vs_a, hs_b, vs_b;
    wire [15:0] rgb_a, rgb_b;
    wire [4:0] led_a, led_b;
    maze_top #(
        .USE_PREVIEW_TICKS(1)
    ) dut (
        .sys_clk(clk),
        .sys_rst_n(rst_n),
        .key_n(key_n),
        .preview_ticks(preview_ticks),
        .hsync(hs_a),
        .vsync(vs_a),
        .rgb(rgb_a),
        .led(led_a)
    );
    maze_top nominal (
        .sys_clk(clk),
        .sys_rst_n(rst_n),
        .key_n(4'hf),
        .preview_ticks(32'd0),
        .hsync(hs_b),
        .vsync(vs_b),
        .rgb(rgb_b),
        .led(led_b)
    );
    always #5 clk = ~clk;
    integer tick_count = 0, press_count = 0, release_count = 0, old_count, old_elapsed, k;
    always @(posedge dut.pclk)
        if (rst_n) begin
            if (dut.tick) tick_count = tick_count + 1;
            if (dut.keys.press[0]) press_count = press_count + 1;
            if (dut.keys.release_pulse[0]) release_count = release_count + 1;
        end
    always @(negedge clk)
        if (rst_n) begin
            if (hs_a !== hs_b || vs_a !== vs_b || dut.x !== nominal.x || dut.y !== nominal.y)
                $fatal(1, "preview altered VGA scan timing");
        end
    task advance;
        input integer count, gap;
        integer j;
        begin
            for (j = 0; j < count; j = j + 1) begin
                @(negedge clk);
                preview_ticks = preview_ticks + 1;
                repeat (gap) @(negedge clk);
            end
        end
    endtask
    initial begin
        repeat (2) @(negedge clk);
        rst_n = 0;
        repeat (3) @(negedge clk);
        rst_n = 1;
        repeat (100) @(negedge clk);
        if (tick_count != 0 || press_count != 0) $fatal(1, "spontaneous preview tick or input");
        // Debounce is based on two wall-time samples, independent of model speed.
        key_n[0] = 0;
        repeat (20) @(negedge clk);
        advance(1, 80);
        if (press_count != 0) $fatal(1, "accepted before two samples");
        advance(1, 1000);
        if (press_count != 1 || dut.down[0] != 1)
            $fatal(
                1,
                "preview press sampling: presses=%0d down=%b samples=%0d seen=%0d source=%0d",
                press_count,
                dut.down,
                dut.keys.count[0],
                dut.preview_seen,
                preview_ticks
            );
        advance(5, 30);
        if (press_count != 1) $fatal(1, "held key repeats");
        key_n[0] = 1;
        repeat (20) @(negedge clk);
        advance(2, 80);
        if (release_count != 1 || dut.down[0] != 0) $fatal(1, "preview release sampling");
        dut.game.state = 2;
        dut.game.elapsed = 0;
        old_count = tick_count;
        advance(100, 20);
        if (tick_count - old_count != 100 || dut.game.elapsed != 100)
            $fatal(1, "100 external ticks must equal one logical second");
        old_count = tick_count;
        @(negedge clk);
        preview_ticks = preview_ticks + 7;
        repeat (40) @(negedge clk);
        if (tick_count - old_count != 7 || dut.game.elapsed != 107)
            $fatal(1, "dropped elapsed ticks");
        repeat (1000) @(negedge clk);
        if (dut.game.elapsed != 107) $fatal(1, "clock progressed without external time");
        if (nominal.tick_count >= 250000) $fatal(1, "nominal divider overflow");
        $display(
            "PASS timebase_tb: stable logical seconds, sampled debounce, held keys, catch-up and unchanged VGA timing");
        $finish;
    end
    initial begin
        #500000;
        $fatal(1, "timebase timeout");
    end
endmodule
