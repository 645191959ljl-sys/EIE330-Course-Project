function [14:0] glyph;
    input [7:0] c;
    begin
        case (c)
            8'd48:   glyph = 15'b111101101101111;
            8'd49:   glyph = 15'b010110010010111;
            8'd50:   glyph = 15'b110001010100111;
            8'd51:   glyph = 15'b110001010001110;
            8'd52:   glyph = 15'b101101111001001;
            8'd53:   glyph = 15'b111100110001110;
            8'd54:   glyph = 15'b011100111101111;
            8'd55:   glyph = 15'b111001010010010;
            8'd56:   glyph = 15'b111101111101111;
            8'd57:   glyph = 15'b111101111001110;
            8'd65:   glyph = 15'b010101111101101;
            8'd66:   glyph = 15'b110101110101110;
            8'd67:   glyph = 15'b011100100100011;
            8'd68:   glyph = 15'b110101101101110;
            8'd69:   glyph = 15'b111100110100111;
            8'd70:   glyph = 15'b111100110100100;
            8'd71:   glyph = 15'b011100101101011;
            8'd72:   glyph = 15'b101101111101101;
            8'd73:   glyph = 15'b111010010010111;
            8'd75:   glyph = 15'b101101110101101;
            8'd76:   glyph = 15'b100100100100111;
            8'd77:   glyph = 15'b101111111101101;
            8'd78:   glyph = 15'b101111111111101;
            8'd79:   glyph = 15'b010101101101010;
            8'd80:   glyph = 15'b110101110100100;
            8'd81:   glyph = 15'b010101101111011;
            8'd82:   glyph = 15'b110101110101101;
            8'd83:   glyph = 15'b011100010001110;
            8'd84:   glyph = 15'b111010010010010;
            8'd85:   glyph = 15'b101101101101111;
            8'd86:   glyph = 15'b101101101101010;
            8'd87:   glyph = 15'b101101111111101;
            8'd88:   glyph = 15'b101101010101101;
            8'd89:   glyph = 15'b101101010010010;
            8'd90:   glyph = 15'b111001010100111;
            8'd47:   glyph = 15'b001001010100100;
            8'd46:   glyph = 15'b000000000000010;
            8'd63:   glyph = 15'b110001010000010;
            8'd43:   glyph = 15'b000010111010000;
            default: glyph = 0;
        endcase
    end
endfunction
function text_pixel;
    input integer x, y, ox, oy, scale, len;
    input [255:0] text;
    integer dx, dy, idx, gx, gy;
    reg [ 7:0] ch;
    reg [14:0] bits;
    begin
        text_pixel = 0;
        dx = x - ox;
        dy = y - oy;
        if (dx >= 0 && dy >= 0 && dy < 5 * scale && dx < len * 4 * scale) begin
            idx  = dx / (4 * scale);
            gx   = (dx / scale) % 4;
            gy   = dy / scale;
            ch   = text >> ((len - 1 - idx) * 8);
            bits = glyph(ch);
            if (gx < 3) text_pixel = bits[14-gy*3-gx];
        end
    end
endfunction
function integer decimal_width;
    input [31:0] val;
    begin
        if (val >= 1000000000) decimal_width = 10;
        else if (val >= 100000000) decimal_width = 9;
        else if (val >= 10000000) decimal_width = 8;
        else if (val >= 1000000) decimal_width = 7;
        else if (val >= 100000) decimal_width = 6;
        else if (val >= 10000) decimal_width = 5;
        else if (val >= 1000) decimal_width = 4;
        else if (val >= 100) decimal_width = 3;
        else if (val >= 10) decimal_width = 2;
        else decimal_width = 1;
    end
endfunction
wire [9:0] hp_slash_x = 176 + 16 * decimal_width(health);

function number_pixel;
    input integer x, y, ox, oy, scale;
    input [31:0] val;
    integer dx, dy, place, width, gx, gy, digit;
    reg [14:0] bits;
    begin
        number_pixel = 0;
        dx = x - ox;
        dy = y - oy;
        if (dx >= 0 && dx < 40 * scale && dy >= 0 && dy < 5 * scale) begin
            width = decimal_width(val);
            gx = (dx / scale) % 4;
            gy = dy / scale;
            place = width - 1 - dx / (4 * scale);
            if (place >= 0 && gx < 3) begin
                case (place)
                    9: digit = val / 1000000000;
                    8: digit = (val / 100000000) % 10;
                    7: digit = (val / 10000000) % 10;
                    6: digit = (val / 1000000) % 10;
                    5: digit = (val / 100000) % 10;
                    4: digit = (val / 10000) % 10;
                    3: digit = (val / 1000) % 10;
                    2: digit = (val / 100) % 10;
                    1: digit = (val / 10) % 10;
                    default: digit = val % 10;
                endcase
                bits = glyph(8'd48 + digit);
                number_pixel = bits[14-gy*3-gx];
            end
        end
    end
endfunction
function [79:0] zone_name;
    input [2:0] zone;
    begin
        case (zone)
            0: zone_name = "CRYPT     ";
            1: zone_name = "MOSS VAULT";
            2: zone_name = "FROST HALL";
            3: zone_name = "EMBER KEEP";
            4: zone_name = "AMETHYST  ";
            default: zone_name = "DUNGEON   ";
        endcase
    end
endfunction
