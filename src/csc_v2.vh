function [23:0] to_rgb;
    input [7:0] y;
    input [7:0] cb;
    input [7:0] cr;

    reg signed [17:0] c, d, e;
    reg signed [17:0] y64;
    reg signed [17:0] r64, g64, b64;
    reg signed [17:0] tmp_r, tmp_g, tmp_b;

    begin
        c = $signed({10'b0, y }) - 18'sd16;
        d = $signed({10'b0, cb}) - 18'sd128;
        e = $signed({10'b0, cr}) - 18'sd128;

        // All intermediate results are scaled by 64.
        // 74*C / 64 = 1.15625*C
        y64 = (c <<< 6) + (c <<< 3) + (c <<< 1);

        // R = (74*C + 102*E) / 64
        r64 = y64
            + (e <<< 6)
            + (e <<< 5)
            + (e <<< 2)
            + (e <<< 1);

        // G = (74*C - 25*D - 52*E) / 64
        g64 = y64
            - (d <<< 4)
            - (d <<< 3)
            - d
            - (e <<< 5)
            - (e <<< 4)
            - (e <<< 2);

        // B = (74*C + 128*D) / 64
        b64 = y64 + (d <<< 7);

        // Round once to nearest integer; ties toward +infinity.
        tmp_r = (r64 + 18'sd32) >>> 6;
        tmp_g = (g64 + 18'sd32) >>> 6;
        tmp_b = (b64 + 18'sd32) >>> 6;

        // Saturate and pack as {R, G, B}.
        if (tmp_r < 18'sd0)
            to_rgb[23:16] = 8'd0;
        else if (tmp_r > 18'sd255)
            to_rgb[23:16] = 8'd255;
        else
            to_rgb[23:16] = tmp_r[7:0];

        if (tmp_g < 18'sd0)
            to_rgb[15:8] = 8'd0;
        else if (tmp_g > 18'sd255)
            to_rgb[15:8] = 8'd255;
        else
            to_rgb[15:8] = tmp_g[7:0];

        if (tmp_b < 18'sd0)
            to_rgb[7:0] = 8'd0;
        else if (tmp_b > 18'sd255)
            to_rgb[7:0] = 8'd255;
        else
            to_rgb[7:0] = tmp_b[7:0];
    end
endfunction
