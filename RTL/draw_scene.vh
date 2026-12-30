// Layers are evaluated in order. A transparent pixel keeps the colour below it.
integer px, py, wx, wy, di, ox, oy, sw, sh, pixel_item;
integer tile_x, tile_y;
reg tile_wall;
wire [10:0] elapsed_seconds = elapsed / 17'd100;
reg [15:0] draw_pixel, item_color, sprite_pixel;
reg lit;
// Center "COLLECTED <amount> GOLD" as the payout gains digits.
wire [9:0] payout_width = 16 * (15 + decimal_width(last_sale));
wire [9:0] payout_left = 320 - payout_width / 2;
wire [9:0] payout_unit = payout_left + payout_width - 64;

always @* begin
    px = pix_x;
    py = pix_y;
    wx = (px - 45) * 10 / 11;
    wy = (py - 38) * 10 / 11;
    draw_pixel = 0;
    tile_x = 0;
    tile_y = 0;
    tile_wall = 0;
    di = 0;
    item_color = 0;
    sprite_pixel = 0;
    lit = 0;
    ox = 0;
    oy = 0;
    sw = 0;
    sh = 0;
    pixel_item = cache_item_id;
    if (px >= 640 || py >= 480) draw_pixel = 0;
    else if (state == START) begin
        if (in_rect(px, py, 52, 59, 536, 382)) begin
            draw_pixel = 16'h0884;
            if (py < 64 || py >= 437) draw_pixel = dungeon_palette[12*level+11];
            if (text_pixel(px, py, 80, 86, 8, 15, "MAZE EXTRACTION")) draw_pixel = 16'hf6d2;
            if (text_pixel(px, py, 90, 153, 5, 10, zone_name(level))) draw_pixel = 16'hb6fb;
            if (text_pixel(
                    px, py, 90, 218, 4, 5, "LEVEL"
                ) || number_pixel(
                    px, py, 188, 218, 4, level + 1
                ))
                draw_pixel = 16'hffff;
            if (text_pixel(px, py, 90, 258, 4, 10, "IRON SWORD")) draw_pixel = 16'hce7b;
            if (text_pixel(
                    px, py, 90, 298, 4, 6, "MAX HP"
                ) || number_pixel(
                    px, py, 200, 298, 4, max_health
                ))
                draw_pixel = 16'hfaac;
            if (text_pixel(px, py, 90, 353, 3, 14, "W/S PICK LEVEL")) draw_pixel = 16'hae58;
            if (text_pixel(px, py, 90, 392, 5, 9, "A+D ENTER")) draw_pixel = 16'hf6d2;
            if (in_rect(px, py, 420, 209, 96, 96)) begin
                sprite_pixel = knight_pixel((px - 420) / 6, (py - 209) / 6, 8, 8);
                if (sprite_pixel != 0) draw_pixel = sprite_pixel;
            end
        end else draw_pixel = cave_pixel(level, px, py);
    end else if (state == WIN) begin
        draw_pixel = cave_pixel(level, px, py);
        if (in_rect(px, py, 88, 82, 464, 304)) draw_pixel = 16'h0884;
        if (text_pixel(px, py, 110, 160, 5, 21, "EXTRACTION SUCCESSFUL"))
            draw_pixel = 16'hc76e;
        if (text_pixel(
                px, py, payout_left, 253, 4, 9, "COLLECTED"
            ) || number_pixel(
                px, py, payout_left + 160, 253, 4, last_sale
            ) || text_pixel(
                px, py, payout_unit, 253, 4, 4, "GOLD"
            ))
            draw_pixel = 16'hfeab;
    end else if (state == DEAD) begin
        draw_pixel = cave_pixel(level, px, py);
        if (in_rect(px, py, 88, 82, 464, 304)) draw_pixel = 16'h0884;
        if (text_pixel(px, py, 120, 124, 5, 8, "YOU DIED")) draw_pixel = 16'hfaac;
        if (text_pixel(
                px, py, 140, 210, 3, 4, "LOOT"
            ) || text_pixel(
                px, py, 240, 210, 3, 1, "0"
            ))
            draw_pixel = 16'hfeab;
        if (text_pixel(
                px, py, 140, 260, 3, 5, "COINS"
            ) || number_pixel(
                px, py, 240, 260, 3, coins
            ))
            draw_pixel = 16'hffff;
        if (text_pixel(
                px, py, 140, 305, 2, 6, "MAX HP"
            ) || number_pixel(
                px, py, 240, 305, 2, max_health
            ))
            draw_pixel = 16'hfaac;
        if (text_pixel(px, py, 140, 340, 3, 10, "A+D RETURN")) draw_pixel = 16'h8d37;
    end else if (py < 38) begin
        if (py < 23) begin
            draw_pixel = 16'h0884;
            if (text_pixel(
                    px, py, 18, 2, 4, 2, "LV"
                ) || number_pixel(
                    px, py, 57, 2, 4, level + 1
                ))
                draw_pixel = 16'hffff;
            if (text_pixel(
                    px, py, 125, 2, 4, 2, "HP"
                ) || number_pixel(
                    px, py, 176, 2, 4, health
                ))
                draw_pixel = 16'hfaac;
            if (text_pixel(
                    px, py, hp_slash_x, 2, 4, 1, "/"
                ) || number_pixel(
                    px, py, hp_slash_x + 16, 2, 4, max_health
                ))
                draw_pixel = 16'hffff;
            if (text_pixel(
                    px, py, 473, 2, 4, 4, "TIME"
                ) || number_pixel(
                    px, py, 551, 2, 4, elapsed_seconds
                ))
                draw_pixel = 16'h9f71;
        end else begin
            draw_pixel = 16'h1106;
            if (text_pixel(px, py, 18, 25, 2, 10, zone_name(level))) draw_pixel = 16'hf6d2;
            if (text_pixel(px, py, 158, 25, 2, 10, "IRON SWORD")) draw_pixel = 16'hce7b;
            if (text_pixel(
                    px, py, 322, 25, 2, 4, "GOLD"
                ) || number_pixel(
                    px, py, 365, 25, 2, coins
                ))
                draw_pixel = 16'hfeab;
            if (text_pixel(
                    px, py, 475, 25, 2, 4, "LOOT"
                ) || number_pixel(
                    px, py, 518, 25, 2, sale
                ))
                draw_pixel = 16'hf6d2;
        end
    end else if (state != BAG) begin
        if (in_rect(px, py, 45, 38, 550, 418)) begin
            tile_x = wx / 20;
            tile_y = wy / 20;
            tile_wall = wall(level, tile_x, tile_y);
            draw_pixel = dungeon_tile(level, wx, wy, tile_wall,
                                      ((tile_x + tile_y + level) & 1) != 0);
            sprite_pixel = dungeon_sprite(4, wx, wy, exit_main[19:10], exit_main[9:0]);
            if (sprite_pixel != 0) draw_pixel = sprite_pixel;
            for (di = 0; di < 6; di = di + 1)
            if(box_active[di]&&nonempty_boxes[di]&&
                          wy>=box_y[di]-8&&wy<box_y[di]+8)begin
                sprite_pixel = dungeon_sprite(0, wx, wy, box_x[di], box_y[di]);
                if (sprite_pixel != 0) draw_pixel = sprite_pixel;
            end
            for (di = 0; di < 4; di = di + 1)
            if(monster_hp[di]>0&&wy>=monster_y[di]-20&&wy<=monster_y[di]+20)begin
                if (monster_wind[di] > 0 && wind_outline(
                        wx, wy, monster_x[di], monster_y[di]
                    ))
                    draw_pixel = 16'hfaac;
                sprite_pixel =
                    dungeon_sprite(level < 2 ? 2 : 3, wx, wy, monster_x[di], monster_y[di]);
                if (sprite_pixel != 0) begin
                    if (monster_recoil[di] != 0) draw_pixel = 16'hffff;
                    else draw_pixel = sprite_pixel;
                end
                if (in_rect(wx, wy, monster_x[di] - 5, monster_y[di] - 10, 10, 2))
                    draw_pixel = 16'h39a7;
                if (in_rect(
                        wx, wy, monster_x[di] - 5, monster_y[di] - 10, 2 * monster_hp[di], 2
                    ))
                    draw_pixel = 16'hfaac;
            end
            // Transparent pixels leave the maze color visible.
            sprite_pixel = knight_pixel(wx, wy, player_x, player_y);
            if (sprite_pixel != 0) begin
                if (hurt_cool[3]) draw_pixel = 16'hffff;
                else draw_pixel = sprite_pixel;
            end
            // Place the white direction marker along the matching edge.
            case (direction)
                0: lit = in_rect(wx, wy, player_x - 2, player_y - 6, 4, 2);
                1: lit = in_rect(wx, wy, player_x + 5, player_y - 2, 2, 4);
                2: lit = in_rect(wx, wy, player_x - 2, player_y + 5, 4, 2);
                3: lit = in_rect(wx, wy, player_x - 6, player_y - 2, 2, 4);
            endcase
            if (lit) draw_pixel = 16'hffff;
            if (slash_time > 0 && sword_sector(
                    wx - slash_x, wy - slash_y, slash_facing, SWORD_REACH - 4
                ) && !tile_wall)
                draw_pixel = 16'hfeab;
        end else if (py >= 457) begin
            draw_pixel = 16'h0884;
            if (py == 457) draw_pixel = dungeon_palette[12*level+10];
            if (text_pixel(px, py, 45, 463, 3, 7, "W+S ATK")) draw_pixel = 16'hffff;
            if (text_pixel(px, py, 265, 463, 3, 9, "W+S+A BAG")) draw_pixel = 16'hffff;
            if (text_pixel(px, py, 499, 463, 3, 8, "A+D QUIT")) draw_pixel = 16'hffff;
        end else if (in_rect(px, py, 43, 38, 554, 419))
            draw_pixel = dungeon_palette[12*level+10];
        else draw_pixel = cave_pixel(level, px, py);
    end else begin
        draw_pixel = cave_pixel(level, px, py);
        if (in_rect(px, py, 14, 68, 610, 395)) draw_pixel = 16'h0884;
        if (text_pixel(
                px, py, 28, 80, 2, 9, "CHEST 6X6"
            ) || text_pixel(
                px, py, 300, 80, 2, 7, "BAG 4X8"
            ))
            draw_pixel = 16'hc76e;
        if (cache_region != 0) draw_pixel = 16'h18e5;
        // A discarded item can still be in the previous display bank.
        if (pixel_item < 16 &&
            ((cache_region == 1 && item_owner[pixel_item] == 1) ||
             (cache_region == 2 && item_owner[pixel_item] == open_box + 2))) begin
            ox = cache_region == 1 ? 300 : 28;
            oy = 108;
            sw = item_w[pixel_item] * 36;
            sh = item_h[pixel_item] * 36;
            ox = ox + item_x[pixel_item] * 36;
            oy = oy + item_y[pixel_item] * 36;
            if (item_known[pixel_item]) item_color = quality_color(item_q[pixel_item]);
            else item_color = 16'h528b;
            if (in_rect(px, py, ox + 2, oy + 2, sw - 3, sh - 3)) draw_pixel = item_color;
            if (hover_id >= 0 && pixel_item == hover_id && in_rect(
                    px, py, ox, oy, sw, sh
                ) && (!in_rect(
                    px, py, ox + 3, oy + 3, sw - 6, sh - 6
                )))
                draw_pixel = 16'hffff;
            if (!item_known[pixel_item] && text_pixel(px, py, ox + 15, oy + 13, 2, 1, "?"))
                draw_pixel = 16'hffff;
        end
        // Draw the same cell boundaries over empty and occupied cells.
        // Two pixels keep the lines visible in the compact VGA preview too.
        if(cache_region!=0&&((px-(cache_region==1?300:28))%36<2||(py-108)%36<2))
            draw_pixel = 16'h634c;
        if (cursor_panel) ox = 300 + cursor_x * 36;
        else ox = 28 + cursor_x * 36;
        oy = 108 + cursor_y * 36;
        if (in_rect(px, py, ox, oy, 36, 36) && !in_rect(px, py, ox + 2, oy + 2, 32, 32))
            draw_pixel = 16'hfeab;
        if (text_pixel(px, py, 307, 274, 2, 10, "IRON SWORD")) draw_pixel = 16'hce7b;
        if (waiting_for_space && !fit_found && text_pixel(
                px, py, 300, 312, 2, 17, "NO SPACE FOR LOOT"
            ))
            draw_pixel = 16'hfaac;
        if (searching && text_pixel(px, py, 300, 312, 2, 14, "AUTO SEARCHING"))
            draw_pixel = 16'hc76e;
        if (text_pixel(
                px, py, 28, 392, 2, 11, "WASD CURSOR"
            ) || text_pixel(
                px, py, 28, 416, 2, 21, "W+S BACK  W+S+A CLOSE"
            ))
            draw_pixel = 16'h8d37;
        if (waiting_for_space && !fit_found) begin
            if (text_pixel(px, py, 28, 440, 2, 22, "A+D DROP SELECTED ITEM"))
                draw_pixel = 16'hfeab;
        end
        if (text_pixel(px, py, 300, 332, 2, 16, "WORLD STILL RUNS")) draw_pixel = 16'hfaac;
    end
end
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) pixel <= 0;
    else pixel <= draw_pixel;
end
