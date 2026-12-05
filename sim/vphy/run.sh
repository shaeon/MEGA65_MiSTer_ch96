#!/usr/bin/env bash
# Unit test for rtl/mega65_vphy.sv with Icarus Verilog (iverilog -g2012).
set -e
cd "$(dirname "$0")"
OSS=${OSS:-/c/Users/jnngi/Downloads/oss-cad-suite}
export PATH="$OSS/bin:$OSS/lib:$PATH"
iverilog -g2012 -o tb_vphy.vvp tb_vphy.sv ../../rtl/mega65_vphy.sv ../../rtl/netbridge/hdl/netbridge.sv
vvp -n tb_vphy.vvp
