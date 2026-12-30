// Draw the knight back to front. A later layer can overwrite an earlier color.
function [15:0] knight_pixel;
    input integer x, y, cx, cy;
    integer col, row;
    begin
        col = x - cx + 8;
        row = y - cy + 8;
        knight_pixel = 16'h0000;

        // Outline: top of the helmet, head, and wider body.
        if (in_rect(
                col, row, 4, 1, 8, 1
            ) || in_rect(
                col, row, 3, 2, 10, 1
            ) || in_rect(
                col, row, 2, 3, 12, 7
            ) || in_rect(
                col, row, 1, 10, 14, 6
            ) || in_rect(
                col, row, 0, 11, 16, 4
            ))
            knight_pixel = 16'h3926;

        // Face and helmet. The rim and highlights sit over the face color.
        if (in_rect(col, row, 5, 6, 7, 1) || in_rect(col, row, 4, 7, 8, 1))
            knight_pixel = 16'hf610;
        if (in_rect(col, row, 4, 8, 8, 1) || in_rect(col, row, 5, 9, 6, 1))
            knight_pixel = 16'he4cc;
        if (in_rect(col, row, 5, 3, 6, 1) || in_rect(col, row, 4, 4, 8, 1))
            knight_pixel = 16'h71c6;
        if (in_rect(
                col, row, 6, 3, 4, 1
            ) || in_rect(
                col, row, 5, 4, 6, 1
            ) || in_rect(
                col, row, 4, 5, 8, 1
            ) || (row == 6 && col == 4))
            knight_pixel = 16'hbb69;
        if ((row == 5 && (col == 6 || col == 10)) || (row == 8 && col == 5) || in_rect(
                col, row, 7, 9, 3, 1
            ))
            knight_pixel = 16'hf610;
        if (row >= 7 && row < 9 && (col == 6 || col == 10)) knight_pixel = 16'h2148;

        // Arms and boots use mirrored blocks on either side of the body.
        if (in_rect(
                col, row, 3, 10, 2, 2
            ) || in_rect(
                col, row, 11, 10, 2, 2
            ) || (row == 15 && ((col >= 5 && col < 7) || (col >= 9 && col < 11))))
            knight_pixel = 16'hc65b;
        if (in_rect(
                col, row, 2, 12, 2, 2
            ) || in_rect(
                col, row, 12, 12, 2, 2
            ) || (row == 14 && ((col >= 5 && col < 7) || (col >= 9 && col < 11))))
            knight_pixel = 16'h530f;

        // Chest plate and belt, then the chest plate highlight.
        if (in_rect(
                col, row, 5, 11, 6, 1
            ) || in_rect(
                col, row, 4, 12, 2, 1
            ) || in_rect(
                col, row, 10, 12, 2, 1
            ))
            knight_pixel = 16'h8cd6;
        if (in_rect(col, row, 6, 11, 4, 2)) knight_pixel = 16'hc65b;
        if (in_rect(col, row, 5, 13, 6, 1)) knight_pixel = 16'hbb69;
        if (in_rect(col, row, 7, 12, 2, 1)) knight_pixel = 16'h530f;
    end
endfunction
