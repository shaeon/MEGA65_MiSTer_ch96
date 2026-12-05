#!/usr/bin/env bash
# Unit test for rtl/mega65_keymap.sv with Icarus Verilog (iverilog -g2012).
# ps2_device is taken from sys/hps_io.sv, with its local timeout counter
# starting at 0 as on the FPGA (Icarus cannot reach it from the testbench).
set -e
cd "$(dirname "$0")"
OSS=${OSS:-/c/Users/jnngi/Downloads/oss-cad-suite}
export PATH="$OSS/bin:$OSS/lib:$PATH"
awk '/^module ps2_device/,/^endmodule/' ../../sys/hps_io.sv | sed 's/reg \[1:0\] timeout;/reg [1:0] timeout = 0;/' > ps2_device_sim.sv
iverilog -g2012 -o tb_keymap.vvp tb_keymap.sv ../../rtl/mega65_keymap.sv ps2_device_sim.sv
vvp -n tb_keymap.vvp
