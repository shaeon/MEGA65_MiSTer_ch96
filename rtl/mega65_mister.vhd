-- MEGA65 MiSTer port: board-level container.
-- Plays the role of mega65r6.vhdl: wires the upstream "machine" together with
-- slow_devices (attic RAM / cartridge bus) and the attic RAM controller (DDR3
-- by default, or the SDRAM board), and
-- exposes plain signals to the MiSTer top (MEGA65.sv).
--
-- Copyright (C) 2026 Shaeon (Carlos Palmero)
-- Based on mega65r6.vhdl from MEGA65/mega65-core (LGPL-3.0).

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.cputypes.all;

entity mega65_mister is
  generic (
    -- 1: attic RAM in the DDR3 (no SDRAM board needed)
    -- 0: attic RAM in the SDRAM board (sdram_controller)
    attic_in_ddr3 : integer := 1;
    -- Where the attic RAM goes in the DDR3 (see ddr3_attic.vhd)
    attic_base_mb : integer := 768;    -- $30000000
    attic_size_log2 : integer := 26;   -- 64MB
    -- SDRAM only: extra read wait states (0..2, see sdram_controller.vhdl)
    sdram_read_wait : integer := 0;
    -- SDRAM only: 0 runs the SDRAM at 81 MHz (pixelclock, the clock of
    -- slow_devices; safe for every MiSTer SDRAM board), 1 at 162 MHz as on
    -- the MEGA65 boards (too fast for many MiSTer boards)
    sdram_fast : integer := 0;
    -- DDR3 only: 1 runs the attic controller at 162 MHz (clock162, also
    -- DDRAM_CLK) instead of 81 MHz (pixelclock). slow_devices stays at 81:
    -- its requests last two 162 MHz cycles and are latched once.
    ddr3_fast : integer := 0;
    -- 1: the Ethernet controller, for networking through MiSTer NetBridge
    with_net : integer := 0
    );
  port (
    clock27     : in  std_logic;
    cpuclock    : in  std_logic;   -- 40.5 MHz
    pixelclock  : in  std_logic;   -- 81 MHz
    clock162    : in  std_logic;
    clock162m   : in  std_logic;   -- 162 MHz shifted (SDRAM read)
    clock50     : in  std_logic;

    reset_n     : in  std_logic;   -- active low reset request

    -- PS/2 keyboard (from hps_io)
    key_up      : in  std_logic;   -- cursor up held (active high)
    key_left    : in  std_logic;   -- cursor left held (active high)
    no_scanlines : in std_logic;   -- OSD: CRT scan-line emulation off
    key_alt     : in  std_logic;   -- ALT held (OSD: reset to utility menu)
    ps2_clk     : in  std_logic;
    ps2_data    : in  std_logic;

    -- Joysticks, active high: fire, up, down, left, right
    joy_a       : in  std_logic_vector(4 downto 0);
    joy_b       : in  std_logic_vector(4 downto 0);
    -- Paddle/mouse POT lines (0 = capacitor still charging) and the drain strobe
    pot_drain   : out std_logic;
    pot_tick    : out std_logic;   -- 1 MHz tick at which the POT lines are sampled
    pots_a      : in  std_logic_vector(1 downto 0);   -- y, x
    pots_b      : in  std_logic_vector(1 downto 0);

    -- Video (clock27 domain, one pixel per clock27 cycle)
    red         : out unsigned(7 downto 0);
    green       : out unsigned(7 downto 0);
    blue        : out unsigned(7 downto 0);
    hsync       : out std_logic;
    vsync       : out std_logic;
    de          : out std_logic;
    pal50       : out std_logic;

    -- Audio (signed)
    audio_l     : out std_logic_vector(19 downto 0);
    audio_r     : out std_logic_vector(19 downto 0);

    -- SD card (SPI, to the MiSTer SD emulation)
    sd_cs_n     : out std_logic;
    sd_sclk     : out std_logic;
    sd_mosi     : out std_logic;
    sd_miso     : in  std_logic;

    -- SD card bus 1, the MEGA65's external microSD (the I/O board SD slot)
    sd2_cs_n    : out std_logic;
    sd2_sclk    : out std_logic;
    sd2_mosi    : out std_logic;
    sd2_miso    : in  std_logic;

    led         : out std_logic;
    cpu_reset_n : out std_logic;   -- MEGA65 internal reset (for diagnostics)

    -- MiSTer RTC (hps_io RTC[55:0], BCD: sec, min, hour, date, month,
    -- year-2000, weekday 0-6 from Sunday), the same as the MEGA65 RTC
    rtc : in std_logic_vector(55 downto 0);

    -- D81 mounted from the MiSTer menu as the disk in drive 0 (unit 8);
    -- its sectors are at SD card sector D81_SECTOR (see MEGA65.sv)
    d81_mounted  : in std_logic;
    d81_readonly : in std_logic;

    -- SDRAM (attic RAM)
    sdram_a     : out   unsigned(12 downto 0);
    sdram_ba    : out   unsigned(1 downto 0);
    sdram_dq    : inout unsigned(15 downto 0);
    sdram_cke   : out   std_logic;
    sdram_cs_n  : out   std_logic;
    sdram_ras_n : out   std_logic;
    sdram_cas_n : out   std_logic;
    sdram_we_n  : out   std_logic;
    sdram_dqml  : out   std_logic;
    sdram_dqmh  : out   std_logic;

    -- DDR3 (attic RAM when attic_in_ddr3 = 1), clocked by pixelclock
    ddram_busy       : in  std_logic;
    ddram_burstcnt   : out std_logic_vector(7 downto 0);
    ddram_addr       : out std_logic_vector(28 downto 0);
    ddram_dout       : in  std_logic_vector(63 downto 0);
    ddram_dout_ready : in  std_logic;
    ddram_rd         : out std_logic;
    ddram_din        : out std_logic_vector(63 downto 0);
    ddram_be         : out std_logic_vector(7 downto 0);
    ddram_we         : out std_logic;

    -- C65 UART ($D600), to the MiSTer's UART (serial idles high)
    uart_rx          : in  std_logic;
    uart_tx          : out std_logic;

    -- Ethernet controller's RMII side, to the virtual PHY (mega65_vphy.sv).
    -- It runs on cpuclock, with clock162 as its 4x clock.
    eth_rxd_in       : in  unsigned(1 downto 0);
    eth_rxdv_in      : in  std_logic;
    eth_txd_out      : out unsigned(1 downto 0);
    eth_txen_out     : out std_logic
    );
end mega65_mister;

architecture rtl of mega65_mister is

  -- The MEGA65 core is built with the "wukong" target: it has no IEC bus,
  -- ethernet or board-specific I2C peripherals, which is what we want here.
  constant TARGET : mega65_target_t := wukong;

  signal btncpureset : std_logic := '0';
  signal reset_out   : std_logic;

  signal irq_out, nmi_out : std_logic;
  signal cpu_exrom, cpu_game : std_logic;
  signal sector_buffer_mapped : std_logic;

  signal joy3, joy4 : std_logic_vector(4 downto 0);
  signal pot_drain_i : std_logic;
  signal machine_led : std_logic_vector(15 downto 0);
  signal fm_left, fm_right : signed(15 downto 0);
  signal cart_access_count : unsigned(7 downto 0);

  signal slow_access_request_toggle : std_logic;
  signal slow_access_ready_toggle   : std_logic;
  signal slow_access_write          : std_logic;
  signal slow_access_address        : unsigned(27 downto 0);
  signal slow_access_wdata          : unsigned(7 downto 0);
  signal slow_access_rdata          : unsigned(7 downto 0);
  signal slow_prefetched_request_toggle : std_logic;
  signal slow_prefetched_data       : unsigned(7 downto 0);
  signal slow_prefetched_address    : unsigned(26 downto 0);

  signal expansionram_read  : std_logic;
  signal expansionram_write : std_logic;
  signal expansionram_rdata : unsigned(7 downto 0);
  signal expansionram_wdata : unsigned(7 downto 0);
  signal expansionram_address : unsigned(26 downto 0);
  signal expansionram_data_ready_toggle : std_logic;
  signal expansionram_busy : std_logic;
  signal expansionram_current_cache_line : cache_row_t;
  signal expansionram_current_cache_line_address : unsigned(26 downto 3);
  signal expansionram_current_cache_line_valid : std_logic;
  signal expansionram_current_cache_line_next_toggle : std_logic;
  signal expansionram_current_cache_line_prev_toggle : std_logic;

  signal hyper_addr : unsigned(18 downto 3);
  signal hyper_request_toggle : std_logic;
  signal viciv_attic_data : unsigned(7 downto 0);
  signal viciv_attic_data_strobe : std_logic;
  signal sdram_slow_clock : std_logic;
  signal pixelclock_n : std_logic;
  signal sdram_clk  : std_logic;
  signal sdram_clkr : std_logic;
  signal sdram_identical : std_logic;
  signal ddr3_clk : std_logic;

  function bool_sl(b : boolean) return std_logic is
  begin
    if b then return '1'; else return '0'; end if;
  end function;
  constant sdram_flag : std_logic := bool_sl(attic_in_ddr3 /= 1);

  -- Cartridge port (no physical cartridge on MiSTer)
  signal cart_ba, cart_rw, cart_roml, cart_romh, cart_io1, cart_io2 : std_logic;
  signal cart_d : unsigned(7 downto 0);
  signal cart_a : unsigned(15 downto 0);
  signal qspidb_dummy : unsigned(3 downto 0);

  -- Keyboard matrix (unused: PS/2 is used instead)
  signal column : std_logic_vector(8 downto 0);

  signal j21out : std_logic_vector(11 downto 0);
  signal board_sda, board_scl, grove_sda, grove_scl, eth_mdio : std_logic;

  signal portp : unsigned(7 downto 0);
  signal v_hdmi_hsync : std_logic;

  signal irq_combined, nmi_combined : std_logic;

  signal rtc_valid : std_logic;
  signal rtc_bcd   : unsigned(55 downto 0);

begin

  pot_drain <= pot_drain_i;

  -- MiSTer sends the RTC once Linux knows the time; until then it is zero
  rtc_valid <= '1' when rtc(31 downto 24) /= x"00" else '0';
  rtc_bcd   <= unsigned(rtc);


  process(cpuclock)
  begin
    if rising_edge(cpuclock) then
      btncpureset <= reset_n;
    end if;
  end process;

  irq_combined <= irq_out;
  nmi_combined <= nmi_out;
  led <= portp(4);

  attic_ddr3: if attic_in_ddr3 = 1 generate
    ddr3_clk <= clock162 when ddr3_fast /= 0 else pixelclock;
    ddr3ctrl0: entity work.ddr3_attic
      generic map (
        base_mb => attic_base_mb,
        size_log2 => attic_size_log2,
        fast => ddr3_fast /= 0
        )
      port map (
        clk => ddr3_clk,
        reset => '0',

        address => expansionram_address,
        wdata => expansionram_wdata,
        read_request => expansionram_read,
        write_request => expansionram_write,
        rdata => expansionram_rdata,
        data_ready_toggle => expansionram_data_ready_toggle,
        busy => expansionram_busy,

        current_cache_line => expansionram_current_cache_line,
        current_cache_line_address => expansionram_current_cache_line_address,
        current_cache_line_valid => expansionram_current_cache_line_valid,
        expansionram_current_cache_line_next_toggle => expansionram_current_cache_line_next_toggle,
        expansionram_current_cache_line_prev_toggle => expansionram_current_cache_line_prev_toggle,

        ddram_busy => ddram_busy,
        ddram_burstcnt => ddram_burstcnt,
        ddram_addr => ddram_addr,
        ddram_dout => ddram_dout,
        ddram_dout_ready => ddram_dout_ready,
        ddram_rd => ddram_rd,
        ddram_din => ddram_din,
        ddram_be => ddram_be,
        ddram_we => ddram_we
        );

    -- The VIC-IV attic line fetch is not implemented by the SDRAM
    -- controller either (its outputs stay at their defaults)
    viciv_attic_data        <= x"00";
    viciv_attic_data_strobe <= '0';

    -- SDRAM board unused
    sdram_a     <= (others => '0');
    sdram_ba    <= (others => '0');
    sdram_dq    <= (others => 'Z');
    sdram_cke   <= '0';
    sdram_cs_n  <= '1';
    sdram_ras_n <= '1';
    sdram_cas_n <= '1';
    sdram_we_n  <= '1';
    sdram_dqml  <= '1';
    sdram_dqmh  <= '1';
  end generate;

  attic_sdram: if attic_in_ddr3 /= 1 generate
    -- SDRAM clock: 162 MHz (clock162, read data on clock162m at 180
    -- degrees) or 81 MHz (pixelclock, read data on its falling edge). The
    -- SDRAM_CLK pin gets the same 180 degree clock (MEGA65.sv).
    sdram_clocks_fast: if sdram_fast /= 0 generate
      sdram_clk  <= clock162;
      sdram_clkr <= clock162m;
      sdram_identical <= sdram_slow_clock;
    end generate;
    sdram_clocks_slow: if sdram_fast = 0 generate
      pixelclock_n <= not pixelclock;
      sdram_clk  <= pixelclock;
      sdram_clkr <= pixelclock_n;
      -- same clock as the slow_devices side
      sdram_identical <= '1';
    end generate;

    sdramctrl0: entity work.sdram_controller
      generic map (
        col_bits => 9,               -- 32 MB: every MiSTer SDRAM board
        init_at_powerup => true,     -- nothing else initialises it here
        read_wait_states => sdram_read_wait,
        refresh_interval => 1265 - 633 * (1 - sdram_fast)
        )
      port map (
        pixelclock => pixelclock,
        identical_clocks => sdram_identical,
        clock162 => sdram_clk,
        clock162r => sdram_clkr,

        viciv_addr => hyper_addr,
        viciv_request_toggle => hyper_request_toggle,
        viciv_data_out => viciv_attic_data,
        viciv_data_strobe => viciv_attic_data_strobe,

        address => expansionram_address,
        wdata => expansionram_wdata,
        read_request => expansionram_read,
        write_request => expansionram_write,
        rdata => expansionram_rdata,
        data_ready_toggle => expansionram_data_ready_toggle,
        busy => expansionram_busy,

        current_cache_line => expansionram_current_cache_line,
        current_cache_line_address => expansionram_current_cache_line_address,
        current_cache_line_valid => expansionram_current_cache_line_valid,
        expansionram_current_cache_line_next_toggle => expansionram_current_cache_line_next_toggle,
        expansionram_current_cache_line_prev_toggle => expansionram_current_cache_line_prev_toggle,

        sdram_a => sdram_a,
        sdram_ba => sdram_ba,
        sdram_dq => sdram_dq,
        sdram_cke => sdram_cke,
        sdram_cs_n => sdram_cs_n,
        sdram_ras_n => sdram_ras_n,
        sdram_cas_n => sdram_cas_n,
        sdram_we_n => sdram_we_n,
        sdram_dqml => sdram_dqml,
        sdram_dqmh => sdram_dqmh
        );


    ddram_burstcnt <= (others => '0');
    ddram_addr     <= (others => '0');
    ddram_rd       <= '0';
    ddram_din      <= (others => '0');
    ddram_be       <= (others => '0');
    ddram_we       <= '0';
  end generate;

  slow_devices0: entity work.slow_devices
    -- The DDR3 is shared with Linux and the scaler through the HPS bridge:
    -- a read can take well over the default 128 cycles (1.6 us). After a
    -- timeout slow_devices returns a debug byte, and the late answer then
    -- puts its ready toggle out of step, so every later read was wrong.
    generic map (target => TARGET,
                 expansionram_timeout => 65535)
    port map (
      cpuclock => cpuclock,
      pixelclock => pixelclock,
      reset => reset_out,
      cpu_exrom => cpu_exrom,
      cpu_game => cpu_game,
      sector_buffer_mapped => sector_buffer_mapped,

      irq_out => irq_out,
      nmi_out => nmi_out,

      joya => joy3,
      joyb => joy4,

      fm_left => fm_left,
      fm_right => fm_right,

      cart_access_count => cart_access_count,

      slow_access_request_toggle => slow_access_request_toggle,
      slow_access_ready_toggle => slow_access_ready_toggle,
      slow_access_write => slow_access_write,
      slow_access_address => slow_access_address,
      slow_access_wdata => slow_access_wdata,
      slow_access_rdata => slow_access_rdata,

      slow_prefetched_address => slow_prefetched_address,
      slow_prefetched_data => slow_prefetched_data,
      slow_prefetched_request_toggle => slow_prefetched_request_toggle,

      expansionram_data_ready_toggle => expansionram_data_ready_toggle,
      expansionram_busy => expansionram_busy,
      expansionram_read => expansionram_read,
      expansionram_write => expansionram_write,
      expansionram_address => expansionram_address,
      expansionram_rdata => expansionram_rdata,
      expansionram_wdata => expansionram_wdata,

      expansionram_current_cache_line => expansionram_current_cache_line,
      expansionram_current_cache_line_address => expansionram_current_cache_line_address,

      QspiDB => qspidb_dummy,

      cart_nmi => '1',
      cart_irq => '1',
      cart_dma => '1',
      cart_exrom => '1',
      cart_game => '1',
      cart_ba => cart_ba,
      cart_rw => cart_rw,
      cart_roml => cart_roml,
      cart_romh => cart_romh,
      cart_io1 => cart_io1,
      cart_io2 => cart_io2,
      cart_d_in => x"FF",
      cart_d => cart_d,
      cart_a => cart_a
      );

  machine0: entity work.machine
    generic map (cpu_frequency => 40500000,
                 target => TARGET,
                 -- Ethernet through the virtual PHY (mega65_vphy.sv); two RX
                 -- buffers (the fewest the controller works with) to save
                 -- memory blocks
                 num_eth_rx_buffers => 2,
                 with_ethernet => with_net /= 0,
                 hyper_installed => true,
                 -- The CPU reading attic RAM straight from the controller's
                 -- cache line gave corrupted data (Benitoss found the same
                 -- on the Poseidon); reads go through slow_devices instead.
                 -- Software can still turn it on with $D7FE.2.
                 slow_cache_default => '0',
                 -- $D7FE.4 says where the attic RAM is (as in Benitoss's port)
                 sdram_default => sdram_flag,
                 -- Blocks with no use on MiSTer (and no room for them)
                 with_monitor => false,
                 with_overlays => true,
                 with_matrix_mode => false,
                 with_buffered_uart => false,
                 with_touch => false,
                 with_real_floppy => false)
    port map (
      pixelclock => pixelclock,
      cpuclock   => cpuclock,
      uartclock  => cpuclock,
      clock162   => clock162,
      -- The Ethernet controller's clocks: no PHY is wired, so any clock
      -- works as its "50 MHz" one, but clock200 must be exactly 4x it.
      clock200   => clock162,       -- 4 x cpuclock, same PLL
      clock27    => clock27,
      clock50mhz => cpuclock,

      sdram_t_or_hyperram_f => open,  -- we always use the SDRAM
      sdram_slow_clock => sdram_slow_clock,

      pal50_select_out => pal50,

      hyper_addr => hyper_addr,
      hyper_request_toggle => hyper_request_toggle,
      hyper_data => viciv_attic_data,
      hyper_data_strobe => viciv_attic_data_strobe,

      j21out => j21out,

      kbd_datestamp => (others => '0'),
      kbd_commit => (others => '0'),

      btncpureset => btncpureset,
      reset_out => reset_out,
      irq => irq_combined,
      nmi => nmi_combined,
      restore_key => '1',
      sector_buffer_mapped => sector_buffer_mapped,

      qspidb_in => (others => '1'),

      joy3 => joy3,
      joy4 => joy4,

      fm_left => fm_left,
      fm_right => fm_right,

      no_hyppo => '0',

      vsync           => vsync,
      vga_hsync       => open,
      hdmi_hsync      => v_hdmi_hsync,
      vgared          => red,
      vgagreen        => green,
      vgablue         => blue,
      hdmi_dataenable => de,

      iec_data_external => '1',
      iec_clk_external  => '1',
      iec_srq_external  => '1',
      iec_bus_active    => '0',

      buffereduart_ringindicate => (others => '0'),

      porta_pins => column(7 downto 0),
      -- No physical keyboard: the rows read high (no key pressed).
      portb_pins => (others => '1'),
      keyboard_column8 => column(8),
      caps_lock_key => '1',
      -- C65 cursor left/up keys of the physical keyboard: '1' means pressed
      -- (keyboard_to_matrix then holds right shift + cursor right/down), so
      -- they must be '0' as in mega65r6.vhdl.

      -- The MEGA65 ROMs only read the RTC ($FFD7110) when $D629 is below
      -- $0A (a MEGA65 board), so report model 6 (R6) instead of the wukong
      -- ID; nothing else in hyppo or the ROMs depends on it.
      ext_disk0_mounted => d81_mounted,
      ext_disk0_sector => x"7F000000",
      ext_disk0_write_protected => d81_readonly,

      rtc_valid => rtc_valid,
      rtc_bcd => rtc_bcd,
      model_id_override => x"06",
      palemu_disable => no_scanlines,
      led => machine_led,
      keyleft => key_left,
      keyup => key_up,
      keyalt => key_alt,
      mister_opts => "0000",           -- $D69D bits 7-4: no OSD options (yet)

      fa_fire  => not joy_a(4),
      fa_up    => not joy_a(3),
      fa_down  => not joy_a(2),
      fa_left  => not joy_a(1),
      fa_right => not joy_a(0),
      fb_fire  => not joy_b(4),
      fb_up    => not joy_b(3),
      fb_down  => not joy_b(2),
      fb_left  => not joy_b(1),
      fb_right => not joy_b(0),

      fa_potx => pots_a(0),
      fa_poty => pots_a(1),
      fb_potx => pots_b(0),
      fb_poty => pots_b(1),
      pot_drain => pot_drain_i,
      phi_1mhz_ntsc_tick => pot_tick,

      f_index => '1',
      f_track0 => '1',
      f_writeprotect => '1',
      f_rdata => '1',
      f_diskchanged => '1',

      eth_mdio => eth_mdio,
      uart_rx => uart_rx,
      uart_tx => uart_tx,
      eth_rxd => eth_rxd_in,
      eth_rxer => '0',
      eth_rxdv => eth_rxdv_in,
      eth_txd => eth_txd_out,
      eth_txen => eth_txen_out,
      eth_interrupt => '0',

      -- SD card bus 0, the internal card: the mounted image. Bus 1, the
      -- external microSD, which hyppo tries first: the I/O board SD slot
      -- when the OSD option is on (otherwise MISO stays high: no card).
      cs_bo => sd_cs_n,
      sclk_o => sd_sclk,
      mosi_o => sd_mosi,
      miso_i => sd_miso,
      cs2_bo => sd2_cs_n,
      sclk2_o => sd2_sclk,
      mosi2_o => sd2_mosi,
      miso2_i => sd2_miso,

      slow_access_request_toggle => slow_access_request_toggle,
      slow_access_ready_toggle => slow_access_ready_toggle,
      slow_access_address => slow_access_address,
      slow_access_write => slow_access_write,
      slow_access_wdata => slow_access_wdata,
      slow_access_rdata => slow_access_rdata,

      slow_prefetched_address => slow_prefetched_address,
      slow_prefetched_data => slow_prefetched_data,
      slow_prefetched_request_toggle => slow_prefetched_request_toggle,

      slowram_cache_line => expansionram_current_cache_line,
      slowram_cache_line_valid => expansionram_current_cache_line_valid,
      slowram_cache_line_addr => expansionram_current_cache_line_address,
      slowram_cache_line_inc_toggle => expansionram_current_cache_line_next_toggle,
      slowram_cache_line_dec_toggle => expansionram_current_cache_line_prev_toggle,

      cpu_exrom => cpu_exrom,
      cpu_game => cpu_game,
      cart_access_count => cart_access_count,

      aclMISO => '1',
      aclInt1 => '1',
      aclInt2 => '1',

      micData0 => '1',
      micData1 => '1',

      audio_left => audio_l,
      audio_right => audio_r,

      board_sda => board_sda,
      board_scl => board_scl,
      grove_sda => grove_sda,
      grove_scl => grove_scl,

      portp_out => portp,

      ps2data  => ps2_data,
      ps2clock => ps2_clk,

      fpga_temperature => (others => '0'),

      RsRx => '1',

      tmpint => '1',
      tmpct => '1',

      widget_matrix_col_idx => open,
      widget_matrix_col => (others => '1'),
      widget_restore => '1',
      widget_capslock => '1',
      widget_joya => (others => '1'),
      widget_joyb => (others => '1'),

      sw => (others => '0'),
      dipsw => (others => '0'),
      btn => (others => '1')
      );

  hsync <= v_hdmi_hsync;
  cpu_reset_n <= reset_out;

end rtl;
