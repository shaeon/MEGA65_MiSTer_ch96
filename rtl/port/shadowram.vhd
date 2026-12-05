-- MEGA65 MiSTer port: replacement for the generated shadowram-*.vhdl
-- 384KB chip RAM: $00000-$1FFFF RAM, $20000-$3FFFF ROM area, $40000-$5FFFF RAM.
-- Port A: CPU (clkA, read/write). Port B: VIC-IV (clkB, read only).
-- An explicit altsyncram is used: inferring it from VHDL made Quartus
-- duplicate the memory (two read clocks).
-- Initial contents: mif/shadowram.mif (tools/build_roms.sh): OpenROMs at $20000.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library altera_mf;
use altera_mf.altera_mf_components.all;

entity shadowram is
  port (ClkA      : in std_logic;
        addressa  : in integer range 0 to 1048575;
        wea       : in std_logic;
        dia       : in unsigned(7 downto 0);
        writes    : out unsigned(7 downto 0);
        no_writes : out unsigned(7 downto 0);
        doa       : out unsigned(7 downto 0);
        ClkB      : in std_logic;
        addressb  : in unsigned(19 downto 0);
        dob       : out unsigned(7 downto 0)
        );
end shadowram;

architecture rtl of shadowram is
  constant SIZE : integer := 393216;
  signal addr_a, addr_b : std_logic_vector(18 downto 0);
  signal wren_a : std_logic;
  signal q_a, q_b : std_logic_vector(7 downto 0);
  signal write_count    : unsigned(7 downto 0) := x"00";
  signal no_write_count : unsigned(7 downto 0) := x"00";
begin
  writes    <= write_count;
  no_writes <= no_write_count;

  -- Addresses beyond 384KB never reach here (gs4510 checks chipram_size and
  -- viciv clamps), so only the low 19 bits are used.
  addr_a <= std_logic_vector(to_unsigned(addressa mod 524288, 19));
  addr_b <= std_logic_vector(addressb(18 downto 0));
  -- gs4510 already turns writes at or beyond chipram_size into no write at
  -- address 0, so no size check here: it sat on the CPU's worst path.
  wren_a <= wea;

  process(ClkA)
  begin
    if rising_edge(ClkA) then
      if wea /= '0' then
        write_count <= write_count + 1;
      else
        no_write_count <= no_write_count + 1;
      end if;
    end if;
  end process;

  ram : altsyncram
    generic map (
      operation_mode => "BIDIR_DUAL_PORT",
      width_a => 8, widthad_a => 19, numwords_a => SIZE,
      width_b => 8, widthad_b => 19, numwords_b => SIZE,
      width_byteena_a => 1, width_byteena_b => 1,
      outdata_reg_a => "UNREGISTERED", outdata_reg_b => "UNREGISTERED",
      address_reg_b => "CLOCK1", indata_reg_b => "CLOCK1", wrcontrol_wraddress_reg_b => "CLOCK1",
      clock_enable_input_a => "BYPASS", clock_enable_input_b => "BYPASS",
      clock_enable_output_a => "BYPASS", clock_enable_output_b => "BYPASS",
      read_during_write_mode_port_a => "NEW_DATA_NO_NBE_READ",
      read_during_write_mode_port_b => "NEW_DATA_NO_NBE_READ",
      power_up_uninitialized => "FALSE",
      init_file => "rtl/port/mif/shadowram.mif",
      intended_device_family => "Cyclone V",
      lpm_type => "altsyncram"
      )
    port map (
      clock0 => ClkA, address_a => addr_a, data_a => std_logic_vector(dia),
      wren_a => wren_a, q_a => q_a,
      clock1 => ClkB, address_b => addr_b, data_b => (others => '0'),
      wren_b => '0', q_b => q_b
      );

  doa <= unsigned(q_a);
  dob <= unsigned(q_b);
end rtl;
