// Testbench for rtl/mega65_vphy.sv (run: sim/vphy/run.sh).
//
// The MEGA65 side is modelled at the RMII pins: a transmitter that sends
// frames the way ethernet.vhdl does (preamble of "01" dibits, "11", the
// frame and its FCS, low bits first), and a receiver that follows
// ethernet.vhdl's receive state machine (start on RXDV, wait for "01", end
// of preamble on "11", bytes low dibit first, end after three clocks of RXDV
// low) and checks the FCS. The MiSTer side is a DDR model with a small
// NetBridge helper (docs/PROTOCOL.md of MiSTer NetBridge) that sends every
// transmitted frame straight back as a received one.
//
// Checks: frames come back byte for byte with a good FCS, two frames sent
// back to back both arrive, and the guest's MAC is learned and published.
`timescale 1ns/1ps
module tb_vphy;

logic eclk = 0, dclk = 0;
always #12.345 eclk = ~eclk;          // 40.5 MHz
always #6.17   dclk = ~dclk;          // 81 MHz
logic ereset = 1, dreset = 1;

logic [1:0] rxd, txd = 2'b01;
logic       rxdv, txen = 0;

logic [28:0] ddr_addr;
logic        ddr_rd, ddr_we, ddr_busy = 0, ddr_dout_ready = 0;
logic [63:0] ddr_din, ddr_dout = '0;
logic  [7:0] ddr_be;
logic        helper;

mega65_vphy dut (
	.eclk(eclk), .ereset(ereset), .rmii_rxd(rxd), .rmii_rxdv(rxdv), .rmii_txd(txd), .rmii_txen(txen),
	.dclk(dclk), .dreset(dreset),
	.ddr_addr(ddr_addr), .ddr_rd(ddr_rd), .ddr_we(ddr_we), .ddr_din(ddr_din), .ddr_be(ddr_be),
	.ddr_busy(ddr_busy), .ddr_dout(ddr_dout), .ddr_dout_ready(ddr_dout_ready),
	.helper(helper)
);

// ------------------------------------------------------------------ CRC-32
function automatic [31:0] crc_byte(input [31:0] c, input [7:0] b);
	crc_byte = c ^ {24'd0, b};
	for (int k = 0; k < 8; k++) crc_byte = (crc_byte >> 1) ^ (32'hEDB88320 & {32{crc_byte[0]}});
endfunction

// ------------------------------------------------------------------ DDR + helper
localparam [28:0] BASE = 29'h7FE0000;
logic [63:0] mem [0:2047];            // the 16 KB area, word-addressed from BASE
initial for (int i = 0; i < 2048; i++) mem[i] = '0;

function automatic [7:0] rb(input int a); return mem[a >> 3][8*(a & 7) +: 8]; endfunction
task automatic wb(input int a, input [7:0] v); mem[a >> 3][8*(a & 7) +: 8] = v; endtask

int rd_lat = -1; logic [28:0] rd_a;
int busy_rnd;
always @(posedge dclk) begin
	ddr_dout_ready <= 1'b0;
	busy_rnd = $urandom % 8;
	ddr_busy <= (busy_rnd == 0);
	if (rd_lat > 0) rd_lat <= rd_lat - 1;
	if (rd_lat == 0) begin ddr_dout <= mem[rd_a - BASE]; ddr_dout_ready <= 1'b1; rd_lat <= -1; end
	if (!ddr_busy && ddr_rd) begin rd_a <= ddr_addr; rd_lat <= 6 + ($urandom % 10); end
	if (!ddr_busy && ddr_we)
		for (int k = 0; k < 8; k++) if (ddr_be[k]) mem[ddr_addr - BASE][8*k +: 8] = ddr_din[8*k +: 8];
end

// the helper: every 200 dclk, as a polling daemon would
logic [7:0] loopq [0:7][0:2047];
int  loopn [0:7];
int  lq_w = 0, lq_r = 0;
int  tx_seen = 0;
int  h_n, h_slot;
logic [31:0] h_c;
always begin
	repeat (200) @(posedge dclk);
	wb(10, 8'hA5); wb(11, 8'd2);
	if (rb(0) == 8'hE7 && (rb(7) & 1)) begin
		if (rb(4) != rb(9)) begin
			h_n = rb(5) | ((rb(6) & 15) << 8);
			for (int i = 0; i < h_n; i++) loopq[lq_w % 8][i] = rb(16'h800 + i);
			loopn[lq_w % 8] = h_n; lq_w++;
			tx_seen++;
			wb(9, rb(4));
		end
		if (rb(2) != rb(8) && lq_r != lq_w) begin
			h_c = 32'hFFFFFFFF;
			h_slot = 16'h1000 + rb(3) * 16'h800;
			h_n = loopn[lq_r % 8];
			for (int i = 0; i < h_n; i++) begin wb(h_slot + 2 + i, loopq[lq_r % 8][i]); h_c = crc_byte(h_c, loopq[lq_r % 8][i]); end
			lq_r++;
			h_c = ~h_c;
			for (int k = 0; k < 4; k++) wb(h_slot + 2 + h_n + k, h_c[8*k +: 8]);
			wb(h_slot, (h_n + 4) & 255); wb(h_slot + 1, ((h_n + 4) >> 8) & 7);
			wb(8, rb(2));
		end
	end
end

// ------------------------------------------------------------------ MEGA65 TX model
logic [7:0] sent [0:3][0:2047];
int  sentn [0:3];
task automatic send_frame(input int idx);
	automatic logic [31:0] c = 32'hFFFFFFFF;
	automatic int n = sentn[idx];
	automatic logic [7:0] b;
	for (int i = 0; i < n; i++) c = crc_byte(c, sent[idx][i]);
	c = ~c;
	@(posedge eclk); txen <= 1; txd <= 2'b01;
	repeat (30) @(posedge eclk);
	txd <= 2'b11; @(posedge eclk);
	for (int i = 0; i < n + 4; i++) begin
		b = (i < n) ? sent[idx][i] : c[8*(i-n) +: 8];
		for (int k = 0; k < 4; k++) begin txd <= b[2*k +: 2]; @(posedge eclk); end
	end
	txen <= 0; txd <= 2'b01;
	repeat (52) @(posedge eclk);          // the controller's inter-packet gap
endtask

// ------------------------------------------------------------------ MEGA65 RX model
logic [7:0] got [0:3][0:2047];
int  gotn [0:3];
int  ngot = 0;
int  bad_fcs = 0;
logic [7:0] r_bits;
int  r_k, r_n;
logic [2:0] r_dvh;
logic [31:0] r_c;
initial begin
	wait (!ereset);
	forever begin
		@(posedge eclk); while (rxdv !== 1'b1) @(posedge eclk);
		while (rxd != 2'b01) @(posedge eclk);
		while (rxd == 2'b01) @(posedge eclk);
		if (rxd != 2'b11) begin $display("FAIL: junk in preamble"); $finish; end
		r_n = 0; r_k = 0; r_dvh = 3'b111; r_c = 32'hFFFFFFFF;
		forever begin
			@(posedge eclk);
			r_dvh = {r_dvh[1:0], rxdv};
			if (r_dvh == 3'b000) break;
			if (rxdv) begin
				r_bits = {rxd, r_bits[7:2]};
				r_k = r_k + 1;
				if (r_k == 4) begin
					if (ngot < 4) got[ngot][r_n] = r_bits;
					r_c = crc_byte(r_c, r_bits); r_n = r_n + 1; r_k = 0;
				end
			end
		end
		if (r_c != 32'hDEBB20E3) bad_fcs++;        // the CRC residue of a good frame
		$display("%0t RX frame %0d: %0d bytes, crc %08x, tx_seen %0d", $time, ngot, r_n, r_c, tx_seen);
		if (ngot < 4) gotn[ngot] = r_n;
		ngot++;
	end
end

// ------------------------------------------------------------------ test
task automatic mkframe(input int idx, input int n, input int seed);
	for (int i = 0; i < 6; i++) sent[idx][i] = 8'hFF;                         // broadcast
	sent[idx][6] = 8'h02; sent[idx][7] = 8'h47; sent[idx][8] = 8'h53;
	sent[idx][9] = 8'h65; sent[idx][10] = 8'h65; sent[idx][11] = 8'h65;     // the MEGA65's default MAC
	sent[idx][12] = 8'h08; sent[idx][13] = 8'h00;
	for (int i = 14; i < n; i++) sent[idx][i] = (i * 7 + seed) & 255;
	sentn[idx] = n;
endtask

initial begin
	mkframe(0, 60, 1); mkframe(1, 1514, 2); mkframe(2, 64, 3); mkframe(3, 333, 4);
	repeat (20) @(posedge dclk); dreset = 0;
	repeat (10) @(posedge eclk); ereset = 0;
	wait (helper);
	$display("helper attached");
	// frame 2 right behind the long one (both TX slots in use), then a pause
	// as software copying the next frame into the controller would make
	send_frame(0); send_frame(1); send_frame(2);
	repeat (12000) @(posedge eclk);
	send_frame(3);
	fork
		wait (ngot == 4);
		begin repeat (400000) @(posedge eclk); $display("FAIL: timeout, %0d sent to helper, %0d back", tx_seen, ngot); $finish; end
	join_any
	for (int i = 0; i < 4; i++) begin
		if (gotn[i] != sentn[i] + 4) begin
			$display("FAIL: frame %0d is %0d bytes, sent %0d + 4", i, gotn[i], sentn[i]); $finish;
		end
		for (int j = 0; j < sentn[i]; j++)
			if (got[i][j] != sent[i][j]) begin $display("FAIL: frame %0d byte %0d", i, j); $finish; end
	end
	if (bad_fcs) begin $display("FAIL: %0d frames with a bad FCS", bad_fcs); $finish; end
	if (!(rb(16'h10) == 8'h02 && rb(16'h15) == 8'h65 && rb(16'h16) == 8'h31)) begin
		$display("FAIL: MAC/filter not published: %02x..%02x filter %02x", rb(16'h10), rb(16'h15), rb(16'h16)); $finish;
	end
	$display("PASS: 4 frames looped back (60, 1514, 64, 333 bytes), FCS good, MAC learned");
	$finish;
end

endmodule
