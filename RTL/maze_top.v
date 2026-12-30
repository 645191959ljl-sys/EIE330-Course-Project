`timescale 1ns / 1ns
module maze_top #(
    parameter integer PIXEL_HZ = 25000000,
    GAME_CLOCK_HZ = PIXEL_HZ,
    DEBOUNCE_CYCLES = 500000,
    USE_PREVIEW_TICKS = 0,
    PREVIEW_DIRECT_CLOCK = 0,
    COMPACT_RASTER = 0
) (
    input wire sys_clk,
    input wire sys_rst_n,
    input wire [3:0] key_n,
    input wire [31:0] preview_ticks,
    output wire hsync,
    output wire vsync,
    output wire [15:0] rgb,
    output wire [4:0] led
);
    wire pclk, board_pixel_clock, tick;
    wire [9:0] x, y;
    wire [ 9:0] game_x = COMPACT_RASTER && x != 1023 ? (x * 13'd16) / 13'd9 : x;
    wire [ 9:0] game_y = COMPACT_RASTER && y != 1023 ? (y * 13'd16) / 13'd9 : y;
    wire [15:0] pixel;
    wire [3:0] down;
    wire [3:0] nav_down, nav_press;
    wire attack_down, attack_press, use_press, bag_press;
    // The board counts pixel clocks. The preview follows elapsed host ticks.
    localparam integer CLOCKS_PER_TICK = GAME_CLOCK_HZ / 100;
    localparam integer TW = CLOCKS_PER_TICK > 1 ? $clog2(CLOCKS_PER_TICK) : 1;
    localparam [TW-1:0] LAST_TICK = CLOCKS_PER_TICK - 1;
    reg [TW-1:0] tick_count;
    reg [  31:0] preview_seen;
    assign tick = USE_PREVIEW_TICKS ? (preview_seen != preview_ticks) : (tick_count == LAST_TICK);

    pll clock_divider (
        .sys_clk  (sys_clk),
        .sys_rst_n(sys_rst_n),
        .vga_clk  (board_pixel_clock)
    );
    assign pclk = (USE_PREVIEW_TICKS && PREVIEW_DIRECT_CLOCK) ? sys_clk : board_pixel_clock;
    always @(posedge pclk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            tick_count   <= 0;
            preview_seen <= 0;
        end else if (USE_PREVIEW_TICKS) begin
            if (tick) preview_seen <= preview_seen + 1'b1;
        end else if (tick) tick_count <= 0;
        else tick_count <= tick_count + 1'b1;
    end

    // Only held levels drive the decoder. The testbench also checks both edge pulses.
    button_bank #(
        .STABLE_CYCLES(USE_PREVIEW_TICKS ? 2 : DEBOUNCE_CYCLES),
        .USE_ENABLE(USE_PREVIEW_TICKS)
    ) keys (
        .clk(pclk),
        .rst_n(sys_rst_n),
        .key_n(key_n),
        .sample_enable(tick),
        .down(down),
        .press(),
        .release_pulse()
    );
    chord_controls controls (
        .clk(pclk),
        .rst_n(sys_rst_n),
        .tick(tick),
        .down(down),
        .nav_down(nav_down),
        .nav_press(nav_press),
        .attack_down(attack_down),
        .attack_press(attack_press),
        .use_press(use_press),
        .bag_press(bag_press)
    );
    maze_game game (
        .clk(pclk),
        .rst_n(sys_rst_n),
        .tick(tick),
        .nav_down(nav_down),
        .nav_press(nav_press),
        .attack_down(attack_down),
        .attack_press(attack_press),
        .use_press(use_press),
        .bag_press(bag_press),
        .pix_x(game_x),
        .pix_y(game_y),
        .pixel(pixel),
        .led(led)
    );
    // The virtual board can skip most blanking clocks while drawing all 360x270 pixels.
    vga_ctrl #(
        .H_SYNC(COMPACT_RASTER ? 4 : 96),
        .H_BACK(COMPACT_RASTER ? 4 : 40),
        .H_LEFT(COMPACT_RASTER ? 0 : 8),
        .H_VALID(COMPACT_RASTER ? 360 : 640),
        .H_RIGHT(COMPACT_RASTER ? 0 : 8),
        .H_FRONT(COMPACT_RASTER ? 4 : 8),
        .V_SYNC(COMPACT_RASTER ? 1 : 2),
        .V_BACK(COMPACT_RASTER ? 2 : 25),
        .V_TOP(COMPACT_RASTER ? 0 : 8),
        .V_VALID(COMPACT_RASTER ? 270 : 480),
        .V_BOTTOM(COMPACT_RASTER ? 0 : 8)
    ) timing (
        .vga_clk(pclk),
        .sys_rst_n(sys_rst_n),
        .pix_data(pixel),
        .pix_x(x),
        .pix_y(y),
        .hsync(hsync),
        .vsync(vsync),
        .rgb(rgb)
    );
endmodule
