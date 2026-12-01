derive_pll_clocks
derive_clock_uncertainty

# core specific constraints

# SD card emulation: MISO is produced in the 162 MHz SPI sampling domain and
# read by the MEGA65 SD controller one SCLK phase later (several CPU clocks).
set_false_path -from [get_registers {*|sd_card_m65:sd_card|miso*}] -to [get_registers {*|SdCardCtrl:sd0|*}]

# SDRAM attic RAM (MEGA65_ATTIC_SDRAM only): the read data is latched on
# clock162m (SDRAM clock, 180 degrees; or the falling edge of pixelclock when
# the SDRAM runs at 81 MHz) and taken by the controller on clock162 (or
# pixelclock) one and a half cycles later, not half a cycle later (the read
# wait states count from there). The hold check stays on the edge before.
set_multicycle_path -from [get_registers {*|sdram_controller:*|sdram_dq_latched[*]}] -to [get_registers {*|sdram_controller:*|*}] -setup -end 2
set_multicycle_path -from [get_registers {*|sdram_controller:*|sdram_dq_latched[*]}] -to [get_registers {*|sdram_controller:*|*}] -hold -end 1
