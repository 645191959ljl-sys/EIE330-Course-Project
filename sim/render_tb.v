`timescale 1ns / 1ns
module render_tb;
    reg clk = 0, rst_n = 0, use_press = 0;
    reg [9:0] pix_x = 0, pix_y = 0;
    wire [15:0] pixel;
    wire [ 4:0] led;
    maze_game dut (
        .clk(clk),
        .rst_n(rst_n),
        .tick(1'b0),
        .nav_down(4'b0),
        .nav_press(4'b0),
        .attack_down(1'b0),
        .attack_press(1'b0),
        .use_press(use_press),
        .bag_press(1'b0),
        .pix_x(pix_x),
        .pix_y(pix_y),
        .pixel(pixel),
        .led(led)
    );
    always #5 clk = ~clk;
    integer x, y, n, frame, fd;
    task draw_frame;
        input integer num;
        begin
            fd = $fopen($sformatf("frame%0d.raw", num), "wb");
            if (!fd) $fatal(1, "cannot write frame");
            for (y = 0; y < 480; y = y + 1)
            for (x = 0; x < 640; x = x + 1) begin
                pix_x = x;
                pix_y = y;
                @(negedge clk);
                $fwrite(fd, "%c%c", pixel[15:8], pixel[7:0]);
            end
            $fclose(fd);
        end
    endtask
    initial begin
        repeat (4) @(negedge clk);
        rst_n = 1;
        repeat (4) @(negedge clk);
        draw_frame(0);
        for (frame = 0; frame < 5; frame = frame + 1) begin
            dut.state = dut.START;
            dut.level = frame;
            use_press = 1;
            @(negedge clk);
            use_press = 0;
            n = 0;
            while (dut.state == dut.INIT && n < 2000) begin
                @(negedge clk);
                n = n + 1;
            end
            if (dut.state != dut.PLAY) $fatal(1, "layout failed");
            draw_frame(frame + 1);
        end
        $display("PASS six VGA frames from pixel output");
        $finish;
    end
endmodule
