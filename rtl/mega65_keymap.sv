// Keyboard mapping for the MEGA65 core (OSD: Keyboard, PC layout).
//
// Positional: the PS/2 stream from hps_io goes to the MEGA65 unchanged, and
// ps2_to_matrix.vhdl puts each PC key on the MEGA65 key in the same place
// (SHIFT+2 gives ", the key right of P gives @, and so on).
//
// Symbolic: each key event from hps_io (ps2_key) is turned into the MEGA65
// key that types the same character as the PC keycap, for the PC layout
// chosen (US, UK, German or Spanish), and sent as a new PS/2 stream. When the
// MEGA65 key needs SHIFT in another state than the PC (" is SHIFT+2 on
// both, but @ is SHIFT+2 on a US PC and unshifted on the MEGA65), SHIFT is
// released or pressed around it. The MEGA65 key codes sent are the PC scan
// codes that ps2_to_matrix maps to that key position. Keys with no MEGA65
// symbol (umlauts, ñ, ç, dead keys) are dropped; keys the tables leave out
// (letters, digits, F keys, cursor keys...) go through as they are.
module mega65_keymap #(parameter PS2DIV = 2000, parameter HOLD = 810_000)  // HOLD: 20 ms at 40.5 MHz
(
	input             clk,
	input             symbolic,     // OSD: 0 positional, 1 symbolic
	input       [1:0] layout,       // OSD: 0 US, 1 UK, 2 German, 3 Spanish

	input      [10:0] ps2_key,      // hps_io: [10] toggle, [9] pressed, [8] E0, [7:0] code
	input             hps_ps2_clk,  // hps_io's PS/2 stream (positional)
	input             hps_ps2_data,

	output            ps2_clk,
	output            ps2_data
);

// ------------------------------------------------------------------ tables
// The MEGA65 key positions, as the scan codes ps2_to_matrix maps them from.
localparam [8:0] K1 = 9'h016, K2 = 9'h01E, K3 = 9'h026, K6 = 9'h036, K7 = 9'h03D,
                 K8 = 9'h03E, K9 = 9'h046, KPLUS = 9'h04E, KMINUS = 9'h055,
                 KPOUND = 9'h170, KAT = 9'h054, KSTAR = 9'h05B, KUP = 9'h171,
                 KCOLON = 9'h04C, KSEMI = 9'h052, KEQ = 9'h05D, KLEFT = 9'h00E,
                 KCOMMA = 9'h041, KDOT = 9'h049, KSLASH = 9'h04A,
                 KY = 9'h035, KZ = 9'h01A, KLSHIFT = 9'h012, KRSHIFT = 9'h059,
                 KALTGR = 9'h111;

localparam [1:0] PASS = 2'd0, MAP = 2'd1, DROP = 2'd2;
localparam [1:0] S_OFF = 2'd0, S_ON = 2'd1, S_KEEP = 2'd2;

typedef struct packed { logic [1:0] kind; logic [8:0] code; logic [1:0] sh; } xlat_t;

function automatic xlat_t m(input [8:0] c, input [1:0] s); return '{MAP, c, s}; endfunction

function automatic xlat_t lookup(input [1:0] lay, input [8:0] c, input sh, input altgr);
	xlat_t r = '{PASS, c, S_KEEP};
	if (lay == 2'd3) begin                                   // Spanish
		if (altgr) case (c)
			9'h01E: r = m(KAT, S_OFF);                         // @
			9'h026: r = m(K3, S_ON);                           // #
			9'h00E: r = m(KPOUND, S_OFF);                      // backslash
			9'h054: r = m(KCOLON, S_ON);                       // [
			9'h05B: r = m(KSEMI, S_ON);                        // ]
			default: r = '{DROP, c, S_KEEP};                   // { } | ~ € ¬ and the rest
		endcase
		else if (!sh) case (c)
			9'h055, 9'h054, 9'h04C, 9'h052, 9'h05D, 9'h00E:    // ¡, ` (dead), ñ, ´ (dead), ç, º
			         r = '{DROP, c, S_KEEP};
			9'h04E: r = m(K7, S_ON);                           // '
			9'h05B: r = m(KPLUS, S_OFF);                       // +
			9'h061: r = m(KCOMMA, S_ON);                       // <
			9'h04A: r = m(KMINUS, S_OFF);                      // -
			default: ;
		endcase
		else case (c)
			9'h026, 9'h055, 9'h04C, 9'h052, 9'h05D, 9'h00E:    // ·, ¿, Ñ, ¨, Ç, ª
			         r = '{DROP, c, S_KEEP};
			9'h03D: r = m(KSLASH, S_OFF);                      // /
			9'h045: r = m(KEQ, S_OFF);                         // =
			9'h04E: r = m(KSLASH, S_ON);                       // ?
			9'h054: r = m(KUP, S_OFF);                         // ^ (dead)
			9'h05B: r = m(KSTAR, S_OFF);                       // *
			9'h061: r = m(KDOT, S_ON);                         // >
			9'h041: r = m(KSEMI, S_OFF);                       // ;
			9'h049: r = m(KCOLON, S_OFF);                      // :
			9'h04A: r = m(KLEFT, S_OFF);                       // _
			default: ;                                         // ! " $ % & ( ) as on the MEGA65
		endcase
	end else if (lay == 2'd2) begin                                   // German (QWERTZ)
		if (altgr) case (c)
			9'h015: r = m(KAT, S_OFF);                         // @
			9'h03E: r = m(KCOLON, S_ON);                       // [
			9'h046: r = m(KSEMI, S_ON);                        // ]
			9'h04E: r = m(KPOUND, S_OFF);                      // backslash
			default: r = '{DROP, c, S_KEEP};                   // { } ~ | and the rest
		endcase
		else if (c == 9'h01A) r = m(KY, S_KEEP);              // y and z swap places
		else if (c == 9'h035) r = m(KZ, S_KEEP);
		else if (!sh) case (c)
			9'h04E, 9'h055, 9'h054, 9'h04C, 9'h052:            // ß, ´ (dead), ü, ö, ä
			         r = '{DROP, c, S_KEEP};
			9'h05B: r = m(KPLUS, S_OFF);                       // +
			9'h05D: r = m(K3, S_ON);                           // #
			9'h061: r = m(KCOMMA, S_ON);                       // <
			9'h04A: r = m(KMINUS, S_OFF);                      // -
			9'h00E: r = m(KUP, S_OFF);                         // ^ (dead)
			default: ;
		endcase
		else case (c)
			9'h026, 9'h055, 9'h00E, 9'h054, 9'h04C, 9'h052:    // §, `, °, Ü, Ö, Ä
			         r = '{DROP, c, S_KEEP};
			9'h03D: r = m(KSLASH, S_OFF);                      // /
			9'h045: r = m(KEQ, S_OFF);                         // =
			9'h04E: r = m(KSLASH, S_ON);                       // ?
			9'h05B: r = m(KSTAR, S_OFF);                       // *
			9'h05D: r = m(K7, S_ON);                           // '
			9'h061: r = m(KDOT, S_ON);                         // >
			9'h041: r = m(KSEMI, S_OFF);                       // ;
			9'h049: r = m(KCOLON, S_OFF);                      // :
			9'h04A: r = m(KLEFT, S_OFF);                       // _
			default: ;                                         // ! " $ % & ( ) as on the MEGA65
		endcase
	end else begin                                           // US, and UK where it differs
		if (!sh) case (c)
			9'h04E: r = m(KMINUS, S_OFF);                      // -
			9'h055: r = m(KEQ, S_OFF);                         // =
			9'h054: r = m(KCOLON, S_ON);                       // [
			9'h05B: r = m(KSEMI, S_ON);                        // ]
			9'h05D: r = (lay == 2'd1) ? m(K3, S_ON)            // UK #
			                          : m(KPOUND, S_OFF);      // US backslash
			9'h061: r = m(KPOUND, S_OFF);                      // UK backslash (ISO key)
			9'h04C: r = m(KSEMI, S_OFF);                       // ;
			9'h052: r = m(K7, S_ON);                           // '
			default: ;
		endcase
		else case (c)
			9'h01E: if (lay != 2'd1) r = m(KAT, S_OFF);        // US @ (UK " as on the MEGA65)
			9'h026: if (lay == 2'd1) r = m(KPOUND, S_OFF);     // UK £
			9'h036: r = m(KUP, S_OFF);                         // ^
			9'h03D: r = m(K6, S_ON);                           // &
			9'h03E: r = m(KSTAR, S_OFF);                       // *
			9'h046: r = m(K8, S_ON);                           // (
			9'h045: r = m(K9, S_ON);                           // )
			9'h04E: r = m(KLEFT, S_OFF);                       // _
			9'h055: r = m(KPLUS, S_OFF);                       // +
			9'h04C: r = m(KCOLON, S_OFF);                      // :
			9'h052: r = (lay == 2'd1) ? m(KAT, S_OFF)          // UK @
			                          : m(K2, S_ON);           // US "
			default: ;
		endcase
	end
	return r;
endfunction

// ------------------------------------------------------------------ events
// Keys held down: the PC key and the MEGA65 key sent for it, and whether
// SHIFT was forced for it (then SHIFT goes back to the PC's state when the
// last such key is released).
localparam NSLOT = 8;
logic [NSLOT-1:0] s_valid = '0, s_forced = '0;
logic       [8:0] s_phys [NSLOT];
logic       [8:0] s_sent [NSLOT];

logic phys_l = 0, phys_r = 0, altgr = 0, vshift = 0;
// key events from hps_io, queued as they come (the next one can arrive
// while a SHIFT hold is still running)
logic       old_stb = 0;
logic [9:0] evq [8];
logic [2:0] evq_w = 0, evq_r = 0;
always_ff @(posedge clk) begin
	old_stb <= ps2_key[10];
	if (old_stb != ps2_key[10] && 3'(evq_w + 1'd1) != evq_r) begin
		evq[evq_w] <= ps2_key[9:0];
		evq_w      <= evq_w + 1'd1;
	end
end
wire [9:0] ev = evq[evq_r];

// bytes for the PS/2 stream: up to two events of up to three bytes each.
// After a SHIFT change the next key waits until the line has sent it and
// HOLD clocks more: the MEGA65's key scanners (the ROM's at 60 Hz, and
// matrix_to_ascii, which debounces releases) must see SHIFT settle first,
// or SHIFT up + @ down 3 ms apart reads as SHIFT+@.
logic [7:0] obuf [6];
logic [5:0] ohold;
logic [2:0] olen = 0, opos = 0;
logic [7:0] kbd_byte;
logic       kbd_we = 0;
logic       waiting = 0;
logic [31:0] hold_cnt = 0;
wire        tx_empty;

always_ff @(posedge clk) begin
	logic [8:0] c;
	logic       pressed, pshift, any_forced;
	xlat_t      x;
	int         n, hit, fr;

	kbd_we <= 1'b0;
	if (hold_cnt) hold_cnt <= hold_cnt - 1'd1;
	else if (waiting) begin
		if (tx_empty) begin waiting <= 1'b0; hold_cnt <= HOLD; end
	end else if (opos != olen) begin
		kbd_byte <= obuf[opos];
		kbd_we   <= 1'b1;
		opos     <= opos + 1'd1;
		if (ohold[opos]) begin waiting <= 1'b1; hold_cnt <= 32'd8; end   // 8: let tx_empty see the byte
	end

	if (!symbolic) begin
		evq_r   <= evq_w;
		s_valid <= '0; s_forced <= '0; vshift <= 1'b0; altgr <= 1'b0;
		phys_l <= 1'b0; phys_r <= 1'b0; olen <= 0; opos <= 0;
	end else if (evq_r != evq_w && opos == olen) begin
		evq_r   <= evq_r + 1'd1;            // taken only once the last bytes are out
		c       = ev[8:0];
		pressed = ev[9];
		n       = 0;

		if (c == KLSHIFT || c == KRSHIFT) begin
			pshift = (c == KLSHIFT ? pressed : phys_l) | (c == KRSHIFT ? pressed : phys_r);
			if (c == KLSHIFT) phys_l <= pressed; else phys_r <= pressed;
			if (!(|(s_valid & s_forced)) && pshift != vshift) begin
				emit(n, KLSHIFT, !pshift, 1'b1);
				vshift <= pshift;
			end
		end else if (c == KALTGR && layout[1]) begin
			altgr <= pressed;                                    // German/Spanish AltGr: a layout key only
		end else if (pressed) begin
			pshift = phys_l | phys_r;
			hit = -1; fr = -1;
			for (int i = NSLOT-1; i >= 0; i--) begin
				if (s_valid[i] && s_phys[i] == c) hit = i;
				if (!s_valid[i]) fr = i;
			end
			x = lookup(layout, c, pshift, altgr);
			if (hit >= 0) emit(n, s_sent[hit], 1'b0, 1'b0);            // typematic repeat
			else if (x.kind != DROP && fr >= 0) begin
				if (x.kind == MAP && x.sh != S_KEEP && x.sh[0] != vshift) begin
					emit(n, KLSHIFT, !x.sh[0], 1'b1);
					vshift <= x.sh[0];
				end
				emit(n, x.code, 1'b0, 1'b0);
				s_valid[fr]  <= 1'b1;
				s_forced[fr] <= (x.kind == MAP && x.sh != S_KEEP && x.sh[0] != pshift);
				s_phys[fr]   <= c;
				s_sent[fr]   <= x.code;
			end
		end else begin
			hit = -1;
			for (int i = NSLOT-1; i >= 0; i--) if (s_valid[i] && s_phys[i] == c) hit = i;
			if (hit >= 0) begin
				emit(n, s_sent[hit], 1'b1, 1'b0);
				s_valid[hit] <= 1'b0; s_forced[hit] <= 1'b0;
				any_forced = |(s_valid & s_forced & ~(NSLOT'(1) << hit));
				pshift = phys_l | phys_r;
				if (!any_forced && vshift != pshift) begin
					emit(n, KLSHIFT, !pshift, 1'b1);
					vshift <= pshift;
				end
			end
		end
		olen <= 3'(n);
		opos <= 0;
	end
end

task automatic emit(inout int n, input [8:0] code, input brk, input hold);
	if (code[8]) begin obuf[n] <= 8'hE0; ohold[n] <= 1'b0; n++; end
	if (brk)     begin obuf[n] <= 8'hF0; ohold[n] <= 1'b0; n++; end
	obuf[n] <= code[7:0]; ohold[n] <= hold; n++;
endtask

// ------------------------------------------------------------------ PS/2 out
logic clk_ps2 = 0;
int   div = 0;
always_ff @(posedge clk) begin
	div <= div + 1;
	if (div == PS2DIV) begin clk_ps2 <= ~clk_ps2; div <= 0; end
end

wire sym_clk, sym_data;
ps2_device #(.PS2_FIFO_BITS(5)) ps2_out
(
	.clk_sys(clk),
	.wdata(kbd_byte),
	.we(kbd_we),
	.ps2_clk(clk_ps2),
	.ps2_clk_out(sym_clk),
	.ps2_dat_out(sym_data),
	.tx_empty(tx_empty),
	.ps2_clk_in(1'b1),
	.ps2_dat_in(1'b1),
	.rdata(),
	.rd(1'b1)          // nothing comes from the host; keeps has_data (FIFO write gate) clear
);

assign ps2_clk  = symbolic ? sym_clk  : hps_ps2_clk;
assign ps2_data = symbolic ? sym_data : hps_ps2_data;

endmodule
