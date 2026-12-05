// Testbench for rtl/mega65_mouse1351.sv: models the MEGA65's POT counter
// (mouse_input.vhdl): 1 MHz ticks, drain for ticks 0..255, count the ticks
// from 258 to 512 on which the POT line is low, latch at the end.
`timescale 1ns/1ps
module tb;
reg clk = 0;
always #12.345 clk = ~clk;          // 40.5 MHz

reg [24:0] ps2_mouse = 0;
reg pot_drain = 1;
reg phi = 0;
wire pot_x, pot_y, bl, br;

mega65_mouse1351 #(.STEP_CLKS(200)) dut(.clk(clk), .ps2_mouse(ps2_mouse), .pot_drain(pot_drain), .pot_tick(phi),
	.pot_x(pot_x), .pot_y(pot_y), .btn_left(bl), .btn_right(br));

// phi tick as the MEGA65 makes it: 65 per raster line (2573 clocks), in a burst
// of one every 37 or 38 clocks, then a gap until the next line starts
integer lclk = 0, inl = 0, ph = 0;

always @(posedge clk) begin
	phi <= 0;
	lclk <= (lclk == 2572) ? 0 : lclk + 1;
	if (lclk == 2572) begin inl <= 0; ph <= 0; end
	else if (inl < 65) begin
		ph <= ph + 1;
		if (ph >= ((inl % 3) ? 36 : 37)) begin ph <= 0; phi <= 1; inl <= inl + 1; end
	end
end

integer pot_counter = 0, cx = 0, cy = 0;
reg [7:0] rx = 0, ry = 0;
integer samples = 0;
always @(posedge clk) if (phi) begin
	if (pot_counter < 513) begin
		pot_counter <= pot_counter + 1;
		if (pot_counter == 0) pot_drain <= 1;
		else if (pot_counter == 256) pot_drain <= 0;
		else if (pot_counter > 257) begin
			if (!pot_x && cx != 255) cx <= cx + 1;
			if (!pot_y && cy != 255) cy <= cy + 1;
		end
	end else begin
		pot_counter <= 0;
		rx <= cx; ry <= cy; cx <= 0; cy <= 0;
		samples <= samples + 1;
	end
end

task automatic wait_samples(input integer n);
	integer s0; begin s0 = samples; wait (samples >= s0 + n); end
endtask

task automatic move(input integer x, input integer y, input [2:0] btn);
	begin
		@(posedge clk);
		ps2_mouse[7:0]   <= {2'b00, y < 0, x < 0, 1'b1, btn};
		ps2_mouse[15:8]  <= x[7:0];
		ps2_mouse[23:16] <= y[7:0];
		ps2_mouse[24]    <= ~ps2_mouse[24];
	end
endtask

integer errors = 0, ex = 0, ey = 0;
task automatic check(input string what);
	reg [7:0] wx, wy;
	begin
		wait_samples(3);  // let pending steps drain (fast STEP_CLKS) and a sample complete
		wx = 8'h40 + ((ex & 63) << 1); wy = 8'h40 + ((ey & 63) << 1);
		if (rx !== wx || ry !== wy) begin
			$display("FAIL %s: read x=%02h y=%02h, want %02h %02h", what, rx, ry, wx, wy); errors++;
		end else $display("ok   %s: x=%02h y=%02h", what, rx, ry);
	end
endtask

initial begin
	check("start");
	move(5, 0, 0);   ex += 5;  check("+5 x");
	move(0, -3, 0);  ey -= 3;  check("-3 y");
	move(-12, 7, 0); ex -= 12; ey += 7; check("-12 x +7 y");
	move(40, 0, 0);  ex += 40; check("+40 x (wraps)");
	move(-100, -100, 0); ex -= 100; ey -= 100; check("-100 both");
	for (int i = 0; i < 64; i++) begin move(1, 2, 0); ex += 1; ey += 2; end
	check("64 small moves");
	move(0, 0, 3'b001); @(posedge clk); @(posedge clk);
	if (!(bl && !br)) begin $display("FAIL left button"); errors++; end else $display("ok   left button");
	move(0, 0, 3'b010); @(posedge clk); @(posedge clk);
	if (!(!bl && br)) begin $display("FAIL right button"); errors++; end else $display("ok   right button");
	// every position: sweep x through all 64 values
	for (int i = 0; i < 64; i++) begin move(1, 0, 0); ex += 1; check($sformatf("sweep %0d", i)); end
	if (errors) $display("FAILED: %0d", errors); else $display("ALL PASS");
	$finish;
end
initial begin #2_000_000_000; $display("TIMEOUT"); $finish; end
endmodule
