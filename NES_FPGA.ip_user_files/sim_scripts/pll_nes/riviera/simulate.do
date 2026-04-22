onbreak {quit -force}
onerror {quit -force}

asim +access +r +m+pll_nes  -L xpm -L xil_defaultlib -L unisims_ver -L unimacro_ver -L secureip -O5 xil_defaultlib.pll_nes xil_defaultlib.glbl

set NumericStdNoWarnings 1
set StdArithNoWarnings 1

do {wave.do}

view wave
view structure

do {pll_nes.udo}

run 1000ns

endsim

quit -force
