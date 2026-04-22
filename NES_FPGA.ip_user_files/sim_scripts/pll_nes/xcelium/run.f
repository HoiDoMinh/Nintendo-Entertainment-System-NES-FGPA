-makelib xcelium_lib/xpm -sv \
  "C:/Xilinx/Vivado/2022.2/data/ip/xpm/xpm_cdc/hdl/xpm_cdc.sv" \
-endlib
-makelib xcelium_lib/xpm \
  "C:/Xilinx/Vivado/2022.2/data/ip/xpm/xpm_VCOMP.vhd" \
-endlib
-makelib xcelium_lib/xil_defaultlib \
  "../../../../NES_FPGA.gen/sources_1/ip/pll_nes/pll_nes_clk_wiz.v" \
  "../../../../NES_FPGA.gen/sources_1/ip/pll_nes/pll_nes.v" \
-endlib
-makelib xcelium_lib/xil_defaultlib \
  glbl.v
-endlib

