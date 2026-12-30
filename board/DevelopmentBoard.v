`timescale 1ns / 1ns
module DevelopmentBoard (
    input wire clk,
    reset,
    B2,
    B3,
    B4,
    B5,
`ifdef MAZE_REALTIME_PREVIEW
    input wire [31:0] preview_ticks,
`endif
    output wire h_sync,
    v_sync,
    output wire [15:0] rgb,
    output wire led1,
    led2,
    led3,
    led4,
    led5
);
    // Only the simulation build exposes a wall-clock timebase, like a testbench clock.
    // The normal board retains exactly the course pins and nominal clock/debounce.
`ifdef MAZE_REALTIME_PREVIEW
    localparam PREVIEW = 1;
    wire [31:0] timebase = preview_ticks;
`else
    localparam PREVIEW = 0;
    wire [31:0] timebase = 32'd0;
`endif
    maze_top #(
        .USE_PREVIEW_TICKS(PREVIEW),
        .PREVIEW_DIRECT_CLOCK(PREVIEW),
        .COMPACT_RASTER(PREVIEW)
    ) dut (
        .sys_clk(clk),
        .sys_rst_n(reset),
        .key_n({B5, B4, B3, B2}),
        .preview_ticks(timebase),
        .hsync(h_sync),
        .vsync(v_sync),
        .rgb(rgb),
        .led({led5, led4, led3, led2, led1})
    );
endmodule
