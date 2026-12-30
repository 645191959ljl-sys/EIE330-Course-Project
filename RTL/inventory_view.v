`timescale 1ns / 1ns
// Each bank holds 32 bag cells followed by 36 chest cells.
// Show the previous bank until all 16 item records have been visited.
module inventory_view (
    input wire clk,
    input wire rst_n,
    input wire bag_open,
    input wire [9:0] pix_x,
    input wire [9:0] pix_y,
    input wire [4:0] open_box,
    input wire [4:0] cache_owner,
    input wire [2:0] cache_item_x,
    input wire [2:0] cache_item_y,
    input wire [2:0] cache_item_w,
    input wire [1:0] cache_item_h,
    output reg [3:0] cache_scan_item,
    output reg [1:0] cache_region,
    output wire [6:0] cache_item_id
);
    reg cache_ready;
    reg [6:0] cache_read_address;
    localparam [6:0] EMPTY_CELL = 7'd64;
    reg [6:0] cache_cells[0:135];
    reg cache_bank, cache_clearing;
    reg [6:0] cache_clear_index;
    reg [2:0] cache_scan_x;
    reg [1:0] cache_scan_y;
    wire cache_relevant = (cache_owner == 1) || (open_box != 31 && cache_owner == open_box + 2);
    wire [3:0] cache_cell_x = {1'b0, cache_item_x} + {1'b0, cache_scan_x};
    wire [3:0] cache_cell_y = {1'b0, cache_item_y} + {2'b0, cache_scan_y};
    wire [7:0] cache_build_base = cache_bank ? 8'd0 : 8'd68;
    // The bag starts at zero. Each chest row is six cells wide.
    wire [7:0] bag_offset = cache_cell_y * 8 + cache_cell_x;
    wire [7:0] chest_offset = 32 + cache_cell_y * 6 + cache_cell_x;
    wire [7:0] cache_target = cache_build_base + (cache_owner == 1 ? bag_offset : chest_offset);
    wire [7:0] read_base = cache_bank ? 8'd68 : 8'd0;
    assign cache_item_id = cache_ready && cache_read_address < 68
                          ? cache_cells[read_base + cache_read_address] : EMPTY_CELL;

    wire inside_item = cache_scan_x < cache_item_w && cache_scan_y < cache_item_h;
    wire inside_grid = cache_owner == 1 ? (cache_cell_x < 8 && cache_cell_y < 4)
                                        : (cache_cell_x < 6 && cache_cell_y < 6);
    wire last_cell = cache_scan_x + 1 >= cache_item_w && cache_scan_y + 1 >= cache_item_h;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cache_bank <= 0;
            cache_ready <= 0;
            cache_clearing <= 1;
            cache_clear_index <= 0;
            cache_scan_item <= 0;
            cache_scan_x <= 0;
            cache_scan_y <= 0;
        end else if (!bag_open) begin
            cache_ready <= 0;
            cache_clearing <= 1;
            cache_clear_index <= 0;
            cache_scan_item <= 0;
            cache_scan_x <= 0;
            cache_scan_y <= 0;
        end else if (cache_clearing) begin
            cache_cells[cache_build_base+cache_clear_index] <= EMPTY_CELL;
            if (cache_clear_index == 67) begin
                cache_clearing <= 0;
                cache_scan_item <= 0;
                cache_scan_x <= 0;
                cache_scan_y <= 0;
            end else cache_clear_index <= cache_clear_index + 1'b1;
        end else begin
            if (cache_relevant && inside_item && inside_grid)
                cache_cells[cache_target] <= {1'b0, cache_scan_item};
            if (!cache_relevant || cache_item_w == 0 || cache_item_h == 0 || last_cell) begin
                cache_scan_x <= 0;
                cache_scan_y <= 0;
                if (cache_scan_item == 15) begin
                    cache_bank <= ~cache_bank;
                    cache_ready <= 1;
                    cache_clearing <= 1;
                    cache_clear_index <= 0;
                    cache_scan_item <= 0;
                end else cache_scan_item <= cache_scan_item + 1'b1;
            end else if (cache_scan_x + 1 >= cache_item_w) begin
                cache_scan_x <= 0;
                cache_scan_y <= cache_scan_y + 1'b1;
            end else cache_scan_x <= cache_scan_x + 1'b1;
        end
    end

    always @* begin
        cache_read_address = 0;
        cache_region = 0;
        if (bag_open && pix_y >= 108 && pix_y < 252 && pix_x >= 300 && pix_x < 588) begin
            cache_read_address = ((pix_y - 108) / 36) * 8 + (pix_x - 300) / 36;
            cache_region = 1;
        end else if(bag_open&&open_box!=31&&pix_y>=108&&pix_y<324&&pix_x>=28&&pix_x<244)begin
            cache_read_address = 32 + ((pix_y - 108) / 36) * 6 + (pix_x - 28) / 36;
            cache_region = 2;
        end
    end
endmodule

