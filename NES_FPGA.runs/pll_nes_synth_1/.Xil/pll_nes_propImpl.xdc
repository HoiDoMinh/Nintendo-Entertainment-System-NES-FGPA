set_property SRC_FILE_INFO {cfile:d:/DATA/VBtech/PROJECT/NES_FPGA/NES_FPGA/NES_FPGA.gen/sources_1/ip/pll_nes/pll_nes.xdc rfile:../../../NES_FPGA.gen/sources_1/ip/pll_nes/pll_nes.xdc id:1 order:EARLY scoped_inst:inst} [current_design]
current_instance inst
set_property src_info {type:SCOPED_XDC file:1 line:57 export:INPUT save:INPUT read:READ} [current_design]
set_input_jitter [get_clocks -of_objects [get_ports clk_in1_p]] 0.064
