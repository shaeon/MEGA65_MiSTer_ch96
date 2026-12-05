// SPDX-License-Identifier: GPL-2.0-or-later
// MEGA65 for MiSTer: a virtual Ethernet PHY.
//
// The MEGA65's own Ethernet controller (ethernet.vhdl) talks RMII to a PHY
// chip: two bits per clock of its Ethernet clock, with a preamble and the
// frame check sequence. The DE10-Nano has no PHY the FPGA can reach, so this
// module plays the PHY and passes whole frames to MiSTer NetBridge
// (rtl/netbridge, github.com/jnngill/MiSTer_NetBridge), whose helper on the
// MiSTer's Linux side moves them to and from the network.
//
//   transmit: the controller's dibits (preamble, frame, FCS) are put back
//     into bytes in one of TX_SLOTS frame buffers; NetBridge sends the frame
//     without its FCS (the MiSTer's network card adds a new one).
//   receive: a frame from NetBridge (with the FCS its helper appends) goes
//     into a frame buffer and is played to the controller as dibits, with a
//     preamble and a gap after it.
//
//   Frame buffers are FRAME bytes (1536: the largest Ethernet frame, 1518
//   bytes with its FCS, fits; longer frames are cut), not 2 KB, to save
//   logic: the buffers are in MLABs. TX_SLOTS = 2 keeps a frame the
//   controller sends right behind another (with one slot it is dropped
//   while the first is still going to NetBridge).
//
// The guest's MAC address is set by software inside the controller and is
// not visible from here, so it is learned from the source address of the
// first frame the MEGA65 sends. Until then NetBridge passes every frame and
// the controller filters them itself.
//
// Clocks: eclk is the controller's Ethernet clock (its clock50mhz; any clock
// works, there is no wire, but its clock200 must be exactly four times it),
// dclk the DDRAM clock that NetBridge runs on.
module mega65_vphy #(
    parameter [28:0] BASE = 29'h7FE0000,       // NetBridge area, DDR word address (ARM 0x3FF00000)
    parameter        TX_SLOTS = 2,             // 1 or 2 transmit frame buffers
    parameter        FRAME = 1536              // bytes per frame buffer
) (
    // Ethernet side
    input  logic        eclk,
    input  logic        ereset,
    output logic  [1:0] rmii_rxd,
    output logic        rmii_rxdv,
    input  logic  [1:0] rmii_txd,
    input  logic        rmii_txen,

    // DDR side
    input  logic        dclk,
    input  logic        dreset,
    output logic [28:0] ddr_addr,
    output logic        ddr_rd,
    output logic        ddr_we,
    output logic [63:0] ddr_din,
    output logic  [7:0] ddr_be,
    input  logic        ddr_busy,
    input  logic [63:0] ddr_dout,
    input  logic        ddr_dout_ready,

    output logic        helper                 // dclk: the NetBridge helper answers
);

// ------------------------------------------------------------------ buffers
// TX: TX_SLOTS frames, written on eclk, read on dclk.  RX: one frame,
// written on dclk, read on eclk.  In logic RAM (MLABs): the core's memory
// blocks are all but full, and the Ethernet controller's own buffers need
// the few that are left.
(* ramstyle = "MLAB" *) logic [7:0] txbuf [0:TX_SLOTS*FRAME-1];
(* ramstyle = "MLAB" *) logic [7:0] rxbuf [0:FRAME-1];

logic        tb_we;
logic [11:0] tb_wa, tb_ra;
logic  [7:0] tb_wd, tb_q;
always_ff @(posedge eclk) if (tb_we) txbuf[tb_wa] <= tb_wd;
always_ff @(posedge dclk) tb_q <= txbuf[tb_ra];

logic        rb_we;
logic [10:0] rb_wa, rb_ra;
logic  [7:0] rb_wd, rb_q;
always_ff @(posedge dclk) if (rb_we && rb_wa < FRAME) rxbuf[rb_wa] <= rb_wd;
always_ff @(posedge eclk) rb_q <= rxbuf[rb_ra];

// ------------------------------------------------------------------ handshakes
// Toggles cross between the clocks; a multi-bit value (a length) is set
// before its toggle changes and stays put until the toggle comes back.
logic [1:0] tx_post;        // eclk: slot s holds a frame while tx_post[s] != tx_done[s]
logic [1:0] tx_done;        // dclk
logic [10:0] tx_len [2];    // eclk, bytes without the FCS
logic       rx_post;        // dclk: the RX buffer holds a frame while rx_post != rx_done
logic       rx_done;        // eclk
logic [10:0] rx_len;        // dclk, bytes with the FCS

logic [1:0] tx_done_e1, tx_done_e;   // tx_done seen on eclk
logic [1:0] tx_post_d1, tx_post_d;   // tx_post seen on dclk
logic       rx_post_e1, rx_post_e;
logic       rx_done_d1, rx_done_d;
always_ff @(posedge eclk) begin tx_done_e1 <= tx_done; tx_done_e <= tx_done_e1; rx_post_e1 <= rx_post; rx_post_e <= rx_post_e1; end
always_ff @(posedge dclk) begin tx_post_d1 <= tx_post; tx_post_d <= tx_post_d1; rx_done_d1 <= rx_done; rx_done_d <= rx_done_d1; end

// ------------------------------------------------------------------ eclk: transmit
// The controller drives "01" through the preamble, "11" for the last dibit of
// the start-of-frame delimiter, then the frame and its FCS, low bits first.
typedef enum logic [1:0] { T_IDLE, T_PRE, T_DATA, T_SKIP } tstate_t;
tstate_t     ts;
logic        tslot;         // slot being filled
logic [10:0] tcnt;          // bytes stored
logic  [1:0] tk;            // dibit within the byte
logic  [5:0] tbits;

always_ff @(posedge eclk) begin
	tb_we <= 1'b0;
	if (ereset) begin
		ts <= T_IDLE; tslot <= 1'b0; tx_post <= '0;
	end
	else case (ts)
		T_IDLE: if (rmii_txen) ts <= T_PRE;
		T_PRE: begin
			if (!rmii_txen) ts <= T_IDLE;
			else if (rmii_txd == 2'b11) begin
				// a slot must be free when the frame starts, or the frame is dropped
				if (tx_post[tslot] == tx_done_e[tslot]) ts <= T_DATA; else ts <= T_SKIP;
				tcnt <= '0; tk <= '0;
			end
		end
		T_DATA: begin
			if (!rmii_txen) begin
				// end of frame: keep it if it holds at least a header and the FCS
				if (tcnt >= 11'd18) begin
					tx_len[tslot]  <= tcnt - 11'd4;
					tx_post[tslot] <= ~tx_post[tslot];
					if (TX_SLOTS == 2) tslot <= ~tslot;
				end
				ts <= T_IDLE;
			end
			else begin
				tk <= tk + 2'd1;
				if (tk == 2'd3) begin
					if (tcnt < FRAME) begin
						tb_we <= 1'b1; tb_wa <= tslot ? 12'(FRAME) + 12'(tcnt) : 12'(tcnt); tb_wd <= {rmii_txd, tbits};
						tcnt <= tcnt + 11'd1;
					end
				end
				else tbits <= {rmii_txd, tbits[5:2]};
			end
		end
		T_SKIP: if (!rmii_txen) ts <= T_IDLE;
	endcase
end

// ------------------------------------------------------------------ eclk: receive
// A frame is played as 31 dibits of "01" and one "11" (the preamble and the
// start-of-frame delimiter), its bytes low bits first, then a gap long
// enough for the controller to file the frame (it needs about 60 clocks).
typedef enum logic [1:0] { R_IDLE, R_PRE, R_DATA, R_GAP } rstate_t;
rstate_t     rs;
logic  [7:0] rcnt;          // preamble dibits / gap clocks
logic [10:0] ridx;          // byte being sent
logic  [1:0] rk;
logic  [7:0] rsh;
logic [10:0] rlen;

always_ff @(posedge eclk) begin
	if (ereset) begin
		rs <= R_IDLE; rmii_rxdv <= 1'b0; rmii_rxd <= 2'b00; rx_done <= 1'b0; rb_ra <= '0;
	end
	else case (rs)
		R_IDLE: begin
			rmii_rxdv <= 1'b0; rmii_rxd <= 2'b00;
			rb_ra <= 11'd0;
			if (rx_post_e != rx_done) begin
				rlen <= rx_len; rcnt <= 8'd0; rs <= R_PRE;
			end
		end
		R_PRE: begin
			rmii_rxdv <= 1'b1;
			rmii_rxd  <= (rcnt == 8'd31) ? 2'b11 : 2'b01;
			rcnt <= rcnt + 8'd1;
			if (rcnt == 8'd31) begin
				rsh <= rb_q;                 // byte 0 (rb_ra = 0 since R_IDLE)
				rb_ra <= 11'd1;
				ridx <= 11'd0; rk <= 2'd0; rs <= R_DATA;
			end
		end
		R_DATA: begin
			rmii_rxd <= rsh[1:0];
			rk <= rk + 2'd1;
			if (rk == 2'd3) begin
				if (ridx == rlen - 11'd1) begin
					rx_done <= ~rx_done; rcnt <= 8'd0; rs <= R_GAP;
				end
				else begin
					rsh <= rb_q;             // byte ridx + 1, read since the last byte began
					rb_ra <= ridx + 11'd2;
					ridx <= ridx + 11'd1;
				end
			end
			else rsh <= {2'b00, rsh[7:2]};
		end
		R_GAP: begin
			rmii_rxdv <= 1'b0; rmii_rxd <= 2'b00;
			rcnt <= rcnt + 8'd1;
			if (rcnt == 8'd160) rs <= R_IDLE;
		end
	endcase
end

// ------------------------------------------------------------------ dclk: NetBridge
logic        nb_tx_start, nb_tx_busy, nb_tx_done, nb_tx_rd;
logic [10:0] nb_tx_addr, nb_tx_len;
logic        nb_rx_start, nb_rx_we, nb_rx_end, nb_rx_bcast, nb_rx_mcast;
logic [10:0] nb_rx_len, nb_rx_addr;
logic  [7:0] nb_rx_data;

logic        dslot;         // slot NetBridge sends next
logic        dsending;
logic [47:0] mac;
logic        mac_ok;
logic        rd_d;          // tx_data is valid this clk ...
logic [10:0] rd_a;          // ... for this address

assign tb_ra = dslot ? 12'(FRAME) + 12'(nb_tx_addr) : 12'(nb_tx_addr);

always_ff @(posedge dclk) begin
	nb_tx_start <= 1'b0;
	rd_d <= nb_tx_rd; rd_a <= nb_tx_addr;
	if (dreset) begin
		dsending <= 1'b0; dslot <= 1'b0; tx_done <= '0; rx_post <= 1'b0; mac_ok <= 1'b0; mac <= '0;
	end
	else begin
		if (!dsending && tx_post_d[dslot] != tx_done[dslot]) begin
			nb_tx_len <= tx_len[dslot]; nb_tx_start <= 1'b1; dsending <= 1'b1;
		end
		if (dsending && nb_tx_done) begin
			tx_done[dslot] <= ~tx_done[dslot]; dsending <= 1'b0;
			if (TX_SLOTS == 2) dslot <= ~dslot;
		end
		// learn the guest's MAC from its frames' source address (bytes 6-11)
		if (rd_d && rd_a >= 11'd6 && rd_a <= 11'd11) begin
			mac <= {mac[39:0], tb_q};
			if (rd_a == 11'd11) mac_ok <= 1'b1;
		end
		if (nb_rx_start) rx_len <= nb_rx_len;
		if (nb_rx_end) rx_post <= ~rx_post;
	end
end

assign rb_we = nb_rx_we;
assign rb_wa = nb_rx_addr;
assign rb_wd = nb_rx_data;

// mac is shifted in while a frame is read, so the filter uses a copy taken
// once a whole address is in
logic [47:0] mac_f;
always_ff @(posedge dclk) if (rd_d && rd_a == 11'd12) mac_f <= mac;

netbridge #(.BASE(BASE)) nb (
	.clk(dclk), .reset(dreset),
	.running(1'b1),
	.mac(mac_f),
	// own address, broadcast and multicast once the address is known; until
	// then everything (the controller filters for itself as well)
	.filter(mac_ok ? 8'h31 : 8'h00),
	.helper(helper),
	.tx_start(nb_tx_start), .tx_len(nb_tx_len), .tx_busy(nb_tx_busy), .tx_done(nb_tx_done),
	.tx_rd(nb_tx_rd), .tx_addr(nb_tx_addr), .tx_data(tb_q),
	.rx_ready(rx_post == rx_done_d), .hold(1'b0),
	.rx_start(nb_rx_start), .rx_len(nb_rx_len), .rx_bcast(nb_rx_bcast), .rx_mcast(nb_rx_mcast),
	.rx_we(nb_rx_we), .rx_addr(nb_rx_addr), .rx_data(nb_rx_data), .rx_end(nb_rx_end),
	.ddr_addr(ddr_addr), .ddr_rd(ddr_rd), .ddr_we(ddr_we), .ddr_din(ddr_din), .ddr_be(ddr_be),
	.ddr_busy(ddr_busy), .ddr_dout(ddr_dout), .ddr_dout_ready(ddr_dout_ready)
);

endmodule
