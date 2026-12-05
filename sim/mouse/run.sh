#!/usr/bin/env bash
# Unit test for rtl/mega65_mouse1351.sv with Icarus Verilog (iverilog -g2012).
set -e
cd "$(dirname "$0")"
OSS=${OSS:-/c/Users/jnngi/Downloads/oss-cad-suite}
export PATH="$OSS/bin:$OSS/lib:$PATH"
iverilog -g2012 -o tb_mouse.vvp tb_mouse.sv ../../rtl/mega65_mouse1351.sv
vvp -n tb_mouse.vvp
