//============================================================================
//  MEGA65 for MiSTer
//
//  Port of the MEGA65 core (MEGA65/mega65-core, kept as a git submodule).
//  Copyright (C) 2026 Shaeon (Carlos Palmero)
//
//  This program is free software; you can redistribute it and/or modify it
//  under the terms of the GNU General Public License as published by the Free
//  Software Foundation; either version 2 of the License, or (at your option)
//  any later version.
//============================================================================

module emu
(
	`include "sys/emu_ports.vh"
);

assign ADC_BUS  = 'Z;
assign USER_OUT = '1;
assign {UART_RTS, UART_DTR} = 0;

assign VGA_SL = 0;
assign VGA_F1 = 0;
assign VGA_SCALER  = 0;
assign VGA_DISABLE = 0;
assign HDMI_FREEZE = 0;
assign HDMI_BLACKOUT = 0;
assign HDMI_BOB_DEINT = 0;

assign AUDIO_S   = 1;
assign AUDIO_MIX = 0;

assign BUTTONS   = 0;

wire [1:0] ar = status[122:121];
assign VIDEO_ARX = (!ar) ? 12'd4 : (ar - 1'd1);
assign VIDEO_ARY = (!ar) ? 12'd3 : 12'd0;

`include "build_id.v"
localparam CONF_STR = {
	"MEGA65;UART38400:19200:9600:4800:2400:1200:300;",
	"-;",
	"S0,IMGVHD,Mount SD card;",
	"S1,D81,Drive 8 (D81);",
	"-;",
	"O[122:121],Aspect ratio,Original,Full Screen,[ARC1],[ARC2];",
	"O[3],Swap Joysticks,No,Yes;",
	"O[10:9],Mouse (1351),Port 1,Port 2,Off;",
	"O[4],CRT scanlines,MEGA65,Off;",
`ifndef MEGA65_NO_IOSD
	"O[11],I/O board SD,Off,On;",
`endif
	"-;",
	"O[6],Keyboard,Positional,Symbolic;",
	"H0O[8:7],PC layout,US,UK,German,Spanish;",
	"-;",
	"R[0],Reset;",
	"R[5],Reset to utility menu;",
	"-;",
	"J1,Fire,Fire 2,Fire 3;",
	"jn,A,B,X;",
	"jp,B,A,Y;",
	"V,v",`BUILD_DATE
};

///////////////////////////////////////////////////////////////////////////
// Clocks

wire clock27, cpuclock, pixelclock, clock162, clock162m;
wire pll_locked;

pll pll
(
	.refclk(CLK_50M),
	.rst(0),
	.outclk_0(clock27),
	.outclk_1(cpuclock),
	.outclk_2(pixelclock),
	.outclk_3(clock162),
	.outclk_4(clock162m),
	.locked(pll_locked)
);

///////////////////////////////////////////////////////////////////////////
// HPS

wire        forced_scandoubler;
wire  [1:0] buttons;
wire [127:0] status;
wire [31:0] joy0, joy1;
wire        ps2_kbd_clk, ps2_kbd_data;
wire [10:0] ps2_key;
wire [24:0] ps2_mouse;

// Cursor up/left: the MEGA65 keyboard has them as separate lines (they are
// SHIFT + cursor down/right in the C64 matrix). ps2_to_matrix only fakes
// them with RSHIFT + down/right, which can be seen as a plain cursor down
// when the matrix is scanned between both updates. Drive the separate lines
// from the scancodes too (ps2_key arrives before the serial PS/2 bytes) and
// keep them a few ms after release so they cover the matrix update.
reg key_up = 0, key_left = 0;
always @(posedge cpuclock) begin
	reg old_stb;
	reg up_pressed, left_pressed;
	reg [17:0] up_hold, left_hold;
	old_stb <= ps2_key[10];
	if (old_stb != ps2_key[10] && ps2_key[8]) begin
		if (ps2_key[7:0] == 8'h75) up_pressed   <= ps2_key[9];
		if (ps2_key[7:0] == 8'h6B) left_pressed <= ps2_key[9];
	end
	if (up_pressed) up_hold <= '1; else if (up_hold) up_hold <= up_hold - 1'd1;
	if (left_pressed) left_hold <= '1; else if (left_hold) left_hold <= left_hold - 1'd1;
	key_up   <= up_pressed | (|up_hold);
	key_left <= left_pressed | (|left_hold);
end

wire [31:0] sd_lba[2];
wire  [1:0] sd_rd, sd_wr, sd_ack;
wire  [8:0] sd_buff_addr;
wire  [7:0] sd_buff_dout;
wire  [7:0] sd_buff_din[2];
wire        sd_buff_wr;
wire  [1:0] img_mounted;
wire        img_readonly;
wire [63:0] img_size;

wire [64:0] rtc;

hps_io #(.CONF_STR(CONF_STR), .PS2DIV(2000), .VDNUM(2)) hps_io
(
	.clk_sys(cpuclock),
	.HPS_BUS(HPS_BUS),
	.EXT_BUS(),
	.gamma_bus(),
	.RTC(rtc),

	.forced_scandoubler(forced_scandoubler),
	.buttons(buttons),
	.status(status),
	.status_menumask({15'd0, ~status[6]}),   // H0: PC layout only for Symbolic

	.joystick_0(joy0),
	.joystick_1(joy1),

	.ps2_key(ps2_key),
	.ps2_mouse(ps2_mouse),
	.ps2_kbd_clk_out(ps2_kbd_clk),
	.ps2_kbd_data_out(ps2_kbd_data),
	.ps2_kbd_led_status(3'd0),
	.ps2_kbd_led_use(3'd0),

	.img_mounted(img_mounted),
	.img_readonly(img_readonly),
	.img_size(img_size),

	.sd_lba(sd_lba),
	.sd_blk_cnt('{6'd0, 6'd0}),
	.sd_rd(sd_rd),
	.sd_wr(sd_wr),
	.sd_ack(sd_ack),
	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din(sd_buff_din),
	.sd_buff_wr(sd_buff_wr)
);

///////////////////////////////////////////////////////////////////////////
// Keyboard: positional (hps_io's PS/2 stream as it is) or symbolic (each PC
// symbol on the MEGA65 key that types it, for the PC layout in the OSD).

wire m65_ps2_clk, m65_ps2_data;
mega65_keymap #(.PS2DIV(2000)) keymap
(
	.clk(cpuclock),
	.symbolic(status[6]),
	.layout(status[8:7]),
	.ps2_key(ps2_key),
	.hps_ps2_clk(ps2_kbd_clk),
	.hps_ps2_data(ps2_kbd_data),
	.ps2_clk(m65_ps2_clk),
	.ps2_data(m65_ps2_data)
);

///////////////////////////////////////////////////////////////////////////
// Reset

wire reset_req = RESET | status[0] | status[5] | buttons[1] | ~pll_locked;

// "Reset to utility menu": the MEGA65 enters the utility menu when ALT is
// held while hyppo boots (power on on the real machine). Hold ALT for 3 s
// after the reset.
reg [26:0] alt_hold = 0;
always @(posedge cpuclock) begin
	if (status[5]) alt_hold <= 27'd121_500_000;
	else if (alt_hold) alt_hold <= alt_hold - 1'd1;
end
wire key_alt = |alt_hold;
reg  [15:0] reset_cnt = '1;
always @(posedge cpuclock) begin
	if (reset_req) reset_cnt <= '1;
	else if (reset_cnt) reset_cnt <= reset_cnt - 1'd1;
end
wire reset_n = ~|reset_cnt;

///////////////////////////////////////////////////////////////////////////
// SD card (SPI emulation of the mounted image)

wire sd_cs_n, sd_sclk, sd_mosi, sd_miso;

// SD card bus 1 (the MEGA65's external microSD): the SD slot of the I/O
// board, straight to the card, when "I/O board SD" is on. Hyppo boots from
// bus 1 whenever a card answers there, so it is off by default: a card from
// another core in the slot would stop the MEGA65 from booting its image.
// With it off, or with no card (the framework then holds SD_MISO high),
// bus 1 sees no card and hyppo boots from the image as before.
wire sd2_cs_n, sd2_sclk, sd2_mosi;
// Boards without that slot (Chameleon96) define MEGA65_NO_IOSD: no option,
// and bus 1 never sees a card.
`ifdef MEGA65_NO_IOSD
wire io_sd = 1'b0;
`else
wire io_sd = status[11];
`endif
assign SD_CS   = io_sd ? sd2_cs_n : 1'bZ;
assign SD_SCK  = io_sd ? sd2_sclk : 1'bZ;
assign SD_MOSI = io_sd ? sd2_mosi : 1'bZ;
wire   sd2_miso = io_sd ? SD_MISO : 1'b1;

// One emulated SD card for the MEGA65. Its sectors below D81_SECTOR are the
// VHD image (MiSTer disk 0); from D81_SECTOR on, the D81 image (MiSTer
// disk 1), which sdcardio uses as the disk in drive 0 while it is mounted
// (ext_disk0_*), like a disk in the real floppy drive.
localparam [31:0] D81_SECTOR = 32'h7F000000;

wire [31:0] card_lba;
wire        card_rd, card_wr;
wire        card_d81 = (card_lba[31:24] == D81_SECTOR[31:24]);

assign sd_lba[0] = card_lba;
assign sd_lba[1] = card_lba - D81_SECTOR;
assign sd_rd = {card_rd & card_d81, card_rd & ~card_d81};
assign sd_wr = {card_wr & card_d81, card_wr & ~card_d81};
assign sd_buff_din[1] = sd_buff_din[0];

// Every mount (or eject) from the menu shows drive 0 empty for ~1.6 ms
// first, so sdcardio sees a new disk going in even when one was already
// mounted, and takes drive 0 back from an image hyppo attached since.
reg d81_mounted = 0, d81_readonly = 0, d81_present = 0;
reg [15:0] d81_swap = 0;
always @(posedge cpuclock) begin
	if (img_mounted[1]) begin
		d81_present  <= |img_size;
		d81_readonly <= img_readonly;
		d81_mounted  <= 0;
		d81_swap     <= '1;
	end
	else if (d81_swap) d81_swap <= d81_swap - 1'd1;
	else d81_mounted <= d81_present;
end

sd_card_m65 sd_card
(
	.clk_sys(cpuclock),
	.reset(~reset_n),

	.sdhc(1),
	.img_mounted(img_mounted[0]),
	.img_size(img_size),

	.sd_lba(card_lba),
	.sd_rd(card_rd),
	.sd_wr(card_wr),
	.sd_ack(|sd_ack),

	.sd_buff_addr(sd_buff_addr),
	.sd_buff_dout(sd_buff_dout),
	.sd_buff_din(sd_buff_din[0]),
	.sd_buff_wr(sd_buff_wr),

	.clk_spi(clock162),
	.ss(sd_cs_n),
	.sck(sd_sclk),
	.mosi(sd_mosi),
	.miso(sd_miso)
);

// LED pulse stretcher (~0.2 s) so that short accesses are visible
reg [22:0] sd_led_cnt;
always @(posedge cpuclock) begin
	if (card_rd | card_wr) sd_led_cnt <= '1;
	else if (sd_led_cnt) sd_led_cnt <= sd_led_cnt - 1'd1;
end
assign LED_DISK = {1'b0, |sd_led_cnt};

///////////////////////////////////////////////////////////////////////////
// MEGA65

// MiSTer joystick: [0] right, [1] left, [2] down, [3] up, [4] fire,
// [5] fire 2, [6] fire 3
wire [31:0] joy_a0 = status[3] ? joy1 : joy0;
wire [31:0] joy_b0 = status[3] ? joy0 : joy1;

// USB mouse as a Commodore 1351 on the port chosen in the OSD: position on the
// POT lines, left button = fire, right button = up. On a port without the mouse,
// fire 2 and fire 3 pull POT X and POT Y up, as on two- and three-button C64
// joysticks: a pressed button reads low, a released one 255.
wire        pot_drain, pot_tick, m_potx, m_poty, m_left, m_right;

mega65_mouse1351 mouse1351
(
	.clk(cpuclock),
	.ps2_mouse(ps2_mouse),
	.pot_drain(pot_drain),
	.pot_tick(pot_tick),
	.pot_x(m_potx),
	.pot_y(m_poty),
	.btn_left(m_left),
	.btn_right(m_right)
);

wire mouse_a = status[10:9] == 2'd0;
wire mouse_b = status[10:9] == 2'd1;
wire [4:0] mbtn = {m_left, m_right, 3'b000};
wire [4:0] joy_a = joy_a0[4:0] | (mouse_a ? mbtn : 5'd0);
wire [4:0] joy_b = joy_b0[4:0] | (mouse_b ? mbtn : 5'd0);
wire [1:0] pots_a = mouse_a ? {m_poty, m_potx} : joy_a0[6:5];
wire [1:0] pots_b = mouse_b ? {m_poty, m_potx} : joy_b0[6:5];

wire  [7:0] m_red, m_green, m_blue;
wire        m_hsync, m_vsync, m_de, pal50;
wire [19:0] m_audio_l, m_audio_r;
wire        m_led;
wire        m_cpu_reset_n;

wire [12:0] sdram_a;
wire  [1:0] sdram_ba;

// Attic RAM: DDR3 by default; define MEGA65_ATTIC_SDRAM to use the SDRAM
// board instead
`ifdef MEGA65_ATTIC_SDRAM
localparam ATTIC_DDR3 = 0;
`else
localparam ATTIC_DDR3 = 1;
`endif

// With MEGA65_ATTIC_SDRAM: extra SDRAM read wait states (0, 1 or 2).
// 0 is Benitoss's setting on the Poseidon/NeptUNO; the MiSTer SDRAM board
// may need more (longer traces), so it can be set to try.
// With MEGA65_ATTIC_SDRAM: the SDRAM runs at 81 MHz; define MEGA65_SDRAM_162
// to run it at 162 MHz as on the MEGA65 boards (many MiSTer SDRAM boards are
// not reliable above 120-130 MHz).
// DDR3 attic: define MEGA65_DDR3_162 to run its controller (and DDRAM_CLK)
// at 162 MHz instead of 81 MHz.
`ifdef MEGA65_DDR3_162
localparam DDR3_FAST = 1;
`else
localparam DDR3_FAST = 0;
`endif

`ifdef MEGA65_SDRAM_162
localparam SDRAM_FAST = 1;
`else
localparam SDRAM_FAST = 0;
`endif

`ifdef MEGA65_SDRAM_READ_WAIT
localparam SDRAM_READ_WAIT = `MEGA65_SDRAM_READ_WAIT;
`else
localparam SDRAM_READ_WAIT = 0;
`endif

// Attic RAM window in the DDR3: $30000000, 64MB by default (DE10-Nano, 1GB).
// Boards with less DDR3 set MEGA65_ATTIC_BASE_MB / MEGA65_ATTIC_SIZE_LOG2
// (the Chameleon96 uses 64MB at $10000000).
`ifdef MEGA65_ATTIC_BASE_MB
localparam ATTIC_BASE_MB = `MEGA65_ATTIC_BASE_MB;
`else
localparam ATTIC_BASE_MB = 768;
`endif
`ifdef MEGA65_ATTIC_SIZE_LOG2
localparam ATTIC_SIZE_LOG2 = `MEGA65_ATTIC_SIZE_LOG2;
`else
localparam ATTIC_SIZE_LOG2 = 26;
`endif

wire ddr_clk = DDR3_FAST ? clock162 : pixelclock;
assign DDRAM_CLK = ddr_clk;

///////////////////////////////////////////////////////////////////////////
// Networking: the MEGA65's Ethernet controller through a virtual PHY and
// MiSTer NetBridge (rtl/netbridge), sharing the DDR3 port with the attic RAM.
// Off unless MEGA65_NET is defined: it needs the NetBridge helper, which is
// not part of the official MiSTer framework (about 3,500 ALMs).

`ifdef MEGA65_NET
localparam NET = 1;
`else
localparam NET = 0;
`endif

wire  [7:0] m_ddr_burstcnt;
wire [28:0] m_ddr_addr;
wire        m_ddr_rd, m_ddr_we, m_ddr_busy, m_ddr_dout_ready;
wire [63:0] m_ddr_din;
wire  [7:0] m_ddr_be;

wire [28:0] nb_ddr_addr;
wire        nb_ddr_rd, nb_ddr_we, nb_ddr_busy, nb_ddr_dout_ready;
wire [63:0] nb_ddr_din;
wire  [7:0] nb_ddr_be;

wire  [1:0] eth_rxd, eth_txd;
wire        eth_rxdv, eth_txen;

`ifdef MEGA65_NET
reg [1:0] eth_rst_e = '1, eth_rst_d = '1;
always @(posedge cpuclock)   eth_rst_e <= {eth_rst_e[0], ~reset_n};
always @(posedge ddr_clk)    eth_rst_d <= {eth_rst_d[0], ~reset_n};

mega65_vphy vphy
(
	.eclk(cpuclock), .ereset(eth_rst_e[1]),
	.rmii_rxd(eth_rxd), .rmii_rxdv(eth_rxdv), .rmii_txd(eth_txd), .rmii_txen(eth_txen),
	.dclk(ddr_clk), .dreset(eth_rst_d[1]),
	.ddr_addr(nb_ddr_addr), .ddr_rd(nb_ddr_rd), .ddr_we(nb_ddr_we), .ddr_din(nb_ddr_din), .ddr_be(nb_ddr_be),
	.ddr_busy(nb_ddr_busy), .ddr_dout(DDRAM_DOUT), .ddr_dout_ready(nb_ddr_dout_ready),
	.helper()
);

netbridge_ddram_arb ddr_arb
(
	.clk(ddr_clk), .reset(eth_rst_d[1]),
	.a_addr(m_ddr_addr), .a_burstcnt(m_ddr_burstcnt), .a_rd(m_ddr_rd), .a_we(m_ddr_we),
	.a_din(m_ddr_din), .a_be(m_ddr_be), .a_busy(m_ddr_busy), .a_dout_ready(m_ddr_dout_ready),
	.b_addr(nb_ddr_addr), .b_rd(nb_ddr_rd), .b_we(nb_ddr_we), .b_din(nb_ddr_din), .b_be(nb_ddr_be),
	.b_busy(nb_ddr_busy), .b_dout_ready(nb_ddr_dout_ready),
	.ddr_addr(DDRAM_ADDR), .ddr_burstcnt(DDRAM_BURSTCNT), .ddr_rd(DDRAM_RD), .ddr_we(DDRAM_WE),
	.ddr_din(DDRAM_DIN), .ddr_be(DDRAM_BE), .ddr_busy(DDRAM_BUSY), .ddr_dout_ready(DDRAM_DOUT_READY)
);
`else
// No networking: the attic RAM has the DDR3 port to itself
assign DDRAM_ADDR       = m_ddr_addr;
assign DDRAM_BURSTCNT   = m_ddr_burstcnt;
assign DDRAM_RD         = m_ddr_rd;
assign DDRAM_WE         = m_ddr_we;
assign DDRAM_DIN        = m_ddr_din;
assign DDRAM_BE         = m_ddr_be;
assign m_ddr_busy       = DDRAM_BUSY;
assign m_ddr_dout_ready = DDRAM_DOUT_READY;
assign eth_rxd  = 2'b00;
assign eth_rxdv = 1'b0;
`endif

mega65_mister #(.attic_in_ddr3(ATTIC_DDR3), .attic_base_mb(ATTIC_BASE_MB), .attic_size_log2(ATTIC_SIZE_LOG2),
               .sdram_read_wait(SDRAM_READ_WAIT), .sdram_fast(SDRAM_FAST), .ddr3_fast(DDR3_FAST), .with_net(NET)) mega65
(
	.clock27(clock27),
	.cpuclock(cpuclock),
	.pixelclock(pixelclock),
	.clock162(clock162),
	.clock162m(clock162m),
	.clock50(CLK_50M),

	.reset_n(reset_n),

	.key_up(key_up),
	.key_left(key_left),
	.no_scanlines(status[4]),
	.key_alt(key_alt),
	.ps2_clk(m65_ps2_clk),
	.ps2_data(m65_ps2_data),

	.joy_a(joy_a),
	.joy_b(joy_b),
	.pot_drain(pot_drain),
	.pot_tick(pot_tick),
	.pots_a(pots_a),
	.pots_b(pots_b),

	.red(m_red),
	.green(m_green),
	.blue(m_blue),
	.hsync(m_hsync),
	.vsync(m_vsync),
	.de(m_de),
	.pal50(pal50),

	.audio_l(m_audio_l),
	.audio_r(m_audio_r),

	.sd_cs_n(sd_cs_n),
	.sd_sclk(sd_sclk),
	.sd_mosi(sd_mosi),
	.sd_miso(sd_miso),
	.sd2_cs_n(sd2_cs_n),
	.sd2_sclk(sd2_sclk),
	.sd2_mosi(sd2_mosi),
	.sd2_miso(sd2_miso),

	.led(m_led),
	.cpu_reset_n(m_cpu_reset_n),
	.d81_mounted(d81_mounted),
	.d81_readonly(d81_readonly),

	.sdram_a(SDRAM_A),
	.sdram_ba(SDRAM_BA),
	.sdram_dq(SDRAM_DQ),
	.sdram_cke(SDRAM_CKE),
	.sdram_cs_n(SDRAM_nCS),
	.sdram_ras_n(SDRAM_nRAS),
	.sdram_cas_n(SDRAM_nCAS),
	.sdram_we_n(SDRAM_nWE),
	.sdram_dqml(SDRAM_DQML),
	.sdram_dqmh(SDRAM_DQMH),

	.ddram_busy(m_ddr_busy),
	.ddram_burstcnt(m_ddr_burstcnt),
	.ddram_addr(m_ddr_addr),
	.ddram_dout(DDRAM_DOUT),
	.ddram_dout_ready(m_ddr_dout_ready),
	.ddram_rd(m_ddr_rd),
	.ddram_din(m_ddr_din),
	.ddram_be(m_ddr_be),
	.ddram_we(m_ddr_we),

	.uart_rx(UART_RXD),
	.uart_tx(UART_TXD),

	.eth_rxd_in(eth_rxd),
	.eth_rxdv_in(eth_rxdv),
	.eth_txd_out(eth_txd),
	.eth_txen_out(eth_txen),

	.rtc(rtc[55:0])
);

// Diagnostics while bringing the core up:
//  LED_USER  on = MEGA65 CPU held in reset
//  LED_POWER on = PAL 50 Hz video, off = NTSC 60 Hz
//  LED_DISK     = SD card image access
reg [22:0] rst_led_cnt;
always @(posedge cpuclock) begin
	if (~m_cpu_reset_n) rst_led_cnt <= '1;
	else if (rst_led_cnt) rst_led_cnt <= rst_led_cnt - 1'd1;
end
assign LED_USER  = |rst_led_cnt;
assign LED_POWER = {1'b1, pal50};

// SDRAM clock, forwarded through a DDR output register as in Benitoss's
// Altera port: the phase-shifted 162 MHz clock (clock162m, also used by the
// controller to register read data), or pixelclock (81 MHz) inverted, i.e. at
// 180 degrees too (read data is registered on its falling edge).
wire sdram_clk_out = SDRAM_FAST ? clock162m : pixelclock;
altddio_out
#(
	.extend_oe_disable("OFF"),
	.intended_device_family("Cyclone V"),
	.invert_output("OFF"),
	.lpm_hint("UNUSED"),
	.lpm_type("altddio_out"),
	.oe_reg("UNREGISTERED"),
	.power_up_high("OFF"),
	.width(1)
)
sdramclk_ddr
(
	.datain_h(SDRAM_FAST ? 1'b1 : 1'b0),
	.datain_l(SDRAM_FAST ? 1'b0 : 1'b1),
	.outclock(sdram_clk_out),
	.dataout(SDRAM_CLK),
	.aclr(1'b0),
	.aset(1'b0),
	.oe(1'b1),
	.outclocken(1'b1),
	.sclr(1'b0),
	.sset(1'b0)
);

///////////////////////////////////////////////////////////////////////////
// Video: the MEGA65 pixel driver outputs 720x576@50 / 720x480@60 at 27 MHz

assign CLK_VIDEO = clock27;
assign CE_PIXEL  = 1'b1;

assign VGA_R  = m_red;
assign VGA_G  = m_green;
assign VGA_B  = m_blue;
assign VGA_HS = m_hsync;
assign VGA_VS = m_vsync;
assign VGA_DE = m_de;

///////////////////////////////////////////////////////////////////////////
// Audio

assign AUDIO_L = m_audio_l[19:4];
assign AUDIO_R = m_audio_r[19:4];

endmodule
