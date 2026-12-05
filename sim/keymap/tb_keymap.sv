// Testbench for rtl/mega65_keymap.sv (run: sim/keymap/run.sh).
//
// Drives hps_io-style key events (ps2_key) and decodes the bytes the module
// queues for its PS/2 stream back into key events, then checks them against
// the MEGA65 keys that should be pressed for each PC key.
`timescale 1ns/1ps
module tb_keymap;

logic clk = 0;
always #12.345 clk = ~clk;

logic        symbolic = 1;
logic  [1:0] layout = 0;
logic [10:0] ps2_key = '0;

wire ps2c, ps2d;
mega65_keymap #(.PS2DIV(4), .HOLD(300)) dut (
	.clk(clk), .symbolic(symbolic), .layout(layout),
	.ps2_key(ps2_key), .hps_ps2_clk(1'b1), .hps_ps2_data(1'b1),
	.ps2_clk(ps2c), .ps2_data(ps2d)
);

// registers power up at 0 on the FPGA except where Quartus may choose (has_data)
initial begin
	dut.ps2_out.wptr = 0; dut.ps2_out.rptr = 0; dut.ps2_out.tx_state = 0; dut.ps2_out.rx_state = 0;
	dut.ps2_out.has_data = 1;
end

// the PS/2 line itself: bytes received as ps2_to_matrix does (on falling clock)
int  nser = 0, nq = 0;
logic [7:0] serq [0:255];
logic [10:0] sh;
int  bitn = 0;
always @(negedge ps2c) if (symbolic) begin
	sh = {ps2d, sh[10:1]}; bitn++;
	if (bitn == 11) begin
		bitn = 0;
		if (sh[0] != 0 || sh[10] != 1 || ^sh[9:1] != 1) $display("FAIL: bad PS/2 frame %b", sh);
		serq[nser % 256] = sh[8:1]; nser++;
	end
end

// decode the queued bytes into events {break, E0, code}
logic [9:0] got [0:63];
int  ngot = 0;
logic e0 = 0, f0 = 0;
logic [7:0] wq [0:255];
always @(posedge clk) if (dut.kbd_we) begin
	wq[nq % 256] = dut.kbd_byte; nq++;
	if (dut.kbd_byte == 8'hE0) e0 = 1;
	else if (dut.kbd_byte == 8'hF0) f0 = 1;
	else begin got[ngot] = {f0, e0, dut.kbd_byte}; ngot++; e0 = 0; f0 = 0; end
end

task automatic key(input [8:0] code, input down);
	ps2_key = {~ps2_key[10], down, code};
	repeat (20) @(posedge clk);
	for (int t = 0; nser != nq || dut.evq_r != dut.evq_w || dut.opos != dut.olen || dut.waiting || dut.hold_cnt; t++) begin   // wait until all is sent
		if (t == 20000) begin $display("FAIL: %0d bytes queued, %0d on the PS/2 line", nq, nser); $finish; end
		@(posedge clk);
	end
endtask

task automatic key_fast(input [8:0] code, input down);   // no waiting: events pile up
	ps2_key = {~ps2_key[10], down, code};
	repeat (3) @(posedge clk);
endtask

int fails = 0;
logic [9:0] exp_q [0:63];
int  nexp = 0;
task automatic expect_ev(input brk, input [8:0] code); exp_q[nexp] = {brk, code}; nexp++; endtask
task automatic check(input string name);
	if (ngot != nexp) begin
		$display("FAIL %s: %0d events, expected %0d", name, ngot, nexp); fails++;
	end else for (int i = 0; i < nexp; i++) if (got[i] !== exp_q[i]) begin
		$display("FAIL %s: event %0d is %s%03x, expected %s%03x", name, i,
		         got[i][9] ? "break " : "make ", got[i][8:0], exp_q[i][9] ? "break " : "make ", exp_q[i][8:0]);
		fails++;
	end
	if (fails == 0) $display("ok   %s", name);
	ngot = 0; nexp = 0;
endtask

localparam LSH = 9'h012, RSH = 9'h059, ALTGR = 9'h111;
localparam MK = 1'b0, BR = 1'b1;

initial begin
	repeat (10) @(posedge clk);

	// ---- US
	layout = 0;
	key(LSH, 1); key(9'h01E, 1); key(9'h01E, 0); key(LSH, 0);           // @
	expect_ev(MK, LSH); expect_ev(BR, LSH); expect_ev(MK, 9'h054); expect_ev(BR, 9'h054); expect_ev(MK, LSH); expect_ev(BR, LSH);
	check("US shift+2 = @ (unshifted @ key)");

	key(9'h052, 1); key(9'h052, 0);                                      // '
	expect_ev(MK, LSH); expect_ev(MK, 9'h03D); expect_ev(BR, 9'h03D); expect_ev(BR, LSH);
	check("US ' = shift+7");

	key(RSH, 1); key(9'h052, 1); key(9'h052, 0); key(RSH, 0);           // "
	expect_ev(MK, LSH); expect_ev(MK, 9'h01E); expect_ev(BR, 9'h01E); expect_ev(BR, LSH);
	check("US shift+' = shift+2 (right shift)");

	key(9'h01C, 1); key(9'h01C, 0);                                      // a
	expect_ev(MK, 9'h01C); expect_ev(BR, 9'h01C);
	check("US a passes through");

	key(9'h174, 1); key(9'h174, 0);                                      // cursor right (E0)
	expect_ev(MK, 9'h174); expect_ev(BR, 9'h174);
	check("US cursor right passes through");

	key(LSH, 1); key(9'h01E, 1); key(LSH, 0); key(9'h01E, 0);           // @, shift let go first
	expect_ev(MK, LSH); expect_ev(BR, LSH); expect_ev(MK, 9'h054); expect_ev(BR, 9'h054);
	check("US @ with shift released first");

	key(9'h01E, 1); key(9'h01E, 1); key(9'h01E, 0);                      // 2 with a repeat
	expect_ev(MK, 9'h01E); expect_ev(MK, 9'h01E); expect_ev(BR, 9'h01E);
	check("US repeat");

	key_fast(LSH, 1); key_fast(9'h01E, 1); key_fast(9'h01E, 0); key(LSH, 0);   // @, all at once
	expect_ev(MK, LSH); expect_ev(BR, LSH); expect_ev(MK, 9'h054); expect_ev(BR, 9'h054); expect_ev(MK, LSH); expect_ev(BR, LSH);
	check("US @ with the events back to back");

	// ---- UK
	layout = 1;
	key(LSH, 1); key(9'h01E, 1); key(9'h01E, 0); key(LSH, 0);           // "
	expect_ev(MK, LSH); expect_ev(MK, 9'h01E); expect_ev(BR, 9'h01E); expect_ev(BR, LSH);
	check("UK shift+2 = \"");

	key(LSH, 1); key(9'h026, 1); key(9'h026, 0); key(LSH, 0);           // £
	expect_ev(MK, LSH); expect_ev(BR, LSH); expect_ev(MK, 9'h170); expect_ev(BR, 9'h170); expect_ev(MK, LSH); expect_ev(BR, LSH);
	check("UK shift+3 = pound key (E0 70)");

	key(9'h05D, 1); key(9'h05D, 0);                                      // #
	expect_ev(MK, LSH); expect_ev(MK, 9'h026); expect_ev(BR, 9'h026); expect_ev(BR, LSH);
	check("UK # = shift+3");

	// ---- German
	layout = 2;
	key(9'h035, 1); key(9'h035, 0);                                      // z
	expect_ev(MK, 9'h01A); expect_ev(BR, 9'h01A);
	check("DE z on the MEGA65 Z key");

	key(9'h054, 1); key(9'h054, 0);                                      // ü
	check("DE ue dropped");

	key(ALTGR, 1); key(9'h015, 1); key(9'h015, 0); key(ALTGR, 0);       // @
	expect_ev(MK, 9'h054); expect_ev(BR, 9'h054);
	check("DE AltGr+q = @, AltGr not sent");

	key(LSH, 1); key(9'h03D, 1); key(9'h03D, 0); key(LSH, 0);           // /
	expect_ev(MK, LSH); expect_ev(BR, LSH); expect_ev(MK, 9'h04A); expect_ev(BR, 9'h04A); expect_ev(MK, LSH); expect_ev(BR, LSH);
	check("DE shift+7 = /");

	// ---- Spanish
	layout = 3;
	key(ALTGR, 1); key(9'h01E, 1); key(9'h01E, 0); key(ALTGR, 0);       // @
	expect_ev(MK, 9'h054); expect_ev(BR, 9'h054);
	check("ES AltGr+2 = @");

	key(9'h04E, 1); key(9'h04E, 0);                                      // '
	expect_ev(MK, LSH); expect_ev(MK, 9'h03D); expect_ev(BR, 9'h03D); expect_ev(BR, LSH);
	check("ES ' = shift+7");

	key(9'h04C, 1); key(9'h04C, 0);                                      // �
	check("ES n-tilde dropped");

	key(LSH, 1); key(9'h049, 1); key(9'h049, 0); key(LSH, 0);           // :
	expect_ev(MK, LSH); expect_ev(BR, LSH); expect_ev(MK, 9'h04C); expect_ev(BR, 9'h04C); expect_ev(MK, LSH); expect_ev(BR, LSH);
	check("ES shift+. = :");

	key(9'h035, 1); key(9'h035, 0);                                      // y stays y (QWERTY)
	expect_ev(MK, 9'h035); expect_ev(BR, 9'h035);
	check("ES y not swapped");

	// ---- positional: nothing from the module
	symbolic = 0; layout = 0;
	repeat (5) @(posedge clk);
	key(LSH, 1); key(9'h01E, 1); key(9'h01E, 0); key(LSH, 0);
	check("positional sends nothing of its own");

	for (int i = 0; i < nq; i++) if (serq[i] !== wq[i]) begin
		$display("FAIL: PS/2 byte %0d sent %02x, queued %02x", i, serq[i], wq[i]); fails++; break;
	end
	$display("%0d bytes on the PS/2 line", nser);
	if (fails) $display("FAIL: %0d", fails); else $display("PASS: keyboard mapping");
	$finish;
end

endmodule
