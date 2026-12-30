module scan;
    reg vga_clk = 0, sys_rst_n = 0;
    wire [9:0] pix_x, pix_y;
    wire hsync, vsync;
    wire [15:0] rgb;
    vga_ctrl dut (
        .pix_data(16'hffff),
        .*
    );
    always #1 vga_clk = ~vga_clk;
    integer a = 0, h = 0, v = 0;
    initial begin
        repeat (2) @(negedge vga_clk);
        sys_rst_n = 1;
        repeat (420000) begin
            if (rgb == 65535) a = a + 1;
            if (hsync) h = h + 1;
            if (vsync) v = v + 1;
            @(negedge vga_clk);
        end
        $display("%d %d %d %d %d", a, h, v, dut.cnt_h, dut.cnt_v);
        if (a != 307200 || h != 50400 || v != 1600 || dut.cnt_h != 0 || dut.cnt_v != 0) $fatal;
        $finish;
    end
endmodule
