-- MEGA65 MiSTer port: replacement for the generated colourram.vhdl
-- 32KB colour RAM (entity ram8x32k). Port A: CPU r/w, port B: VIC-IV read.
-- Explicit altsyncram (inference duplicated the memory).
-- Initial contents: mif/colourram.mif (tools/build_roms.sh), the utility
-- menu entries from $0850.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
library altera_mf;
use altera_mf.altera_mf_components.all;

entity ram8x32k is
  port (
    clka  : in  std_logic;
    ena   : in  std_logic;
    wea   : in  std_logic_vector(0 downto 0);
    addra : in  std_logic_vector(14 downto 0);
    dina  : in  std_logic_vector(7 downto 0);
    douta : out std_logic_vector(7 downto 0);
    clkb  : in  std_logic;
    web   : in  std_logic_vector(0 downto 0);
    addrb : in  std_logic_vector(14 downto 0);
    dinb  : in  std_logic_vector(7 downto 0);
    doutb : out std_logic_vector(7 downto 0)
    );
end ram8x32k;

architecture rtl of ram8x32k is
  signal wren_a : std_logic;
begin
  wren_a <= ena and wea(0);

  ram : altsyncram
    generic map (
      operation_mode => "BIDIR_DUAL_PORT",
      width_a => 8, widthad_a => 15, numwords_a => 32768,
      width_b => 8, widthad_b => 15, numwords_b => 32768,
      width_byteena_a => 1, width_byteena_b => 1,
      outdata_reg_a => "UNREGISTERED", outdata_reg_b => "UNREGISTERED",
      address_reg_b => "CLOCK1", indata_reg_b => "CLOCK1", wrcontrol_wraddress_reg_b => "CLOCK1",
      clock_enable_input_a => "NORMAL", clock_enable_input_b => "BYPASS",
      clock_enable_output_a => "BYPASS", clock_enable_output_b => "BYPASS",
      read_during_write_mode_port_a => "NEW_DATA_NO_NBE_READ",
      read_during_write_mode_port_b => "NEW_DATA_NO_NBE_READ",
      power_up_uninitialized => "FALSE",
      init_file => "rtl/port/mif/colourram.mif",
      intended_device_family => "Cyclone V",
      lpm_type => "altsyncram"
      )
    port map (
      clock0 => clka, clocken0 => ena, address_a => addra, data_a => dina,
      wren_a => wren_a, q_a => douta,
      clock1 => clkb, address_b => addrb, data_b => (others => '0'),
      wren_b => '0', q_b => doutb
      );
end rtl;
