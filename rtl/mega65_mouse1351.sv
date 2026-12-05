// Commodore 1351 mouse emulation for the MEGA65 MiSTer core.
//
// The MEGA65 reads paddles and the 1351 like the SID: it drains the POT
// capacitors for 256 ticks of its 1 MHz clock (pot_drain = 1), releases them
// and then counts the ticks (from the second one on) during which each POT line
// is still low. A 1351 answers with a value whose bits 6:1 are its position
// modulo 64. This module counts the same ticks and holds each POT line low for
// exactly as many of them as the value to be read.
//
// MiSTer's mouse movement (ps2_mouse, hps_io format) moves the position one
// 1351 step per mouse unit. Software reads the 1351 once a frame and can only
// tell moves of up to 31 steps apart, so the steps are paced out at no more
// than one every 0.7 ms (24 per frame at 60 Hz, 28 at 50 Hz); faster movement
// is queued and caught up.

module mega65_mouse1351 #(parameter STEP_CLKS = 28_350)   // 0.7 ms at 40.5 MHz
(
	input         clk,
	input  [24:0] ps2_mouse,    // [24] toggle, [23:16] dy, [15:8] dx, [7:0] PS/2 status byte
	input         pot_drain,
	input         pot_tick,     // the MEGA65's 1 MHz POT sampling tick
	output        pot_x,        // 0 = still charging (counted by the MEGA65)
	output        pot_y,
	output        btn_left,     // 1351: fire
	output        btn_right     // 1351: joystick up
);

assign btn_left  = ps2_mouse[0];
assign btn_right = ps2_mouse[1];

// ---- position ----
reg  [5:0] pos_x = 0, pos_y = 0;
reg signed [10:0] pend_x = 0, pend_y = 0;
reg [16:0] step_cnt = 0;
reg        old_tog = 0;

wire signed [9:0] dx = {{1{ps2_mouse[4]}}, ps2_mouse[4], ps2_mouse[15:8]};
wire signed [9:0] dy = {{1{ps2_mouse[5]}}, ps2_mouse[5], ps2_mouse[23:16]};

function automatic signed [10:0] sat_add(input signed [10:0] a, input signed [9:0] b);
	reg signed [11:0] s;
	begin
		s = a + b;
		if (s > 12'sd255) sat_add = 11'sd255;
		else if (s < -12'sd255) sat_add = -11'sd255;
		else sat_add = s[10:0];
	end
endfunction

always @(posedge clk) begin
	reg signed [10:0] nx, ny;
	nx = pend_x;
	ny = pend_y;

	step_cnt <= step_cnt + 1'd1;
	if (step_cnt == STEP_CLKS - 1) begin
		step_cnt <= 0;
		if (nx > 0) begin pos_x <= pos_x + 1'd1; nx = nx - 1'd1; end
		else if (nx < 0) begin pos_x <= pos_x - 1'd1; nx = nx + 1'd1; end
		// PS/2 Y is positive upwards, as is the 1351's
		if (ny > 0) begin pos_y <= pos_y + 1'd1; ny = ny - 1'd1; end
		else if (ny < 0) begin pos_y <= pos_y - 1'd1; ny = ny + 1'd1; end
	end

	old_tog <= ps2_mouse[24];
	if (old_tog != ps2_mouse[24]) begin
		nx = sat_add(nx, dx);
		ny = sat_add(ny, dy);
	end

	pend_x <= nx;
	pend_y <= ny;
end

// ---- POT timing ----
// Value read = $40 + 2 * position (bits 7:6 = 01/10, bit 0 = 0), as a 1351.
// The MEGA65 counts the ticks from the second one after the drain ends; the
// ticks come in bursts (65 per raster line), so they are counted here too
// rather than timed: the line stays low for the first V + 1 ticks.
reg  [8:0] n = 9'h1FF;
reg  [7:0] lat_x = 0, lat_y = 0;
reg        old_drain = 0;

wire [7:0] val_x = 8'h40 + {1'b0, pos_x, 1'b0};
wire [7:0] val_y = 8'h40 + {1'b0, pos_y, 1'b0};

always @(posedge clk) begin
	old_drain <= pot_drain;
	if (pot_drain) begin
		n <= 0;
		if (!old_drain) begin lat_x <= val_x; lat_y <= val_y; end
	end
	else if (pot_tick && ~&n) n <= n + 1'd1;
end

assign pot_x = pot_drain | (n > {1'b0, lat_x});
assign pot_y = pot_drain | (n > {1'b0, lat_y});

endmodule
