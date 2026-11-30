## Basys 3 pins for the smoke design (subset understood by nextpnr-xilinx).
## Clock: 100 MHz oscillator (create_clock without -name: nextpnr-xilinx ignores -name).
set_property PACKAGE_PIN W5 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]
create_clock -period 10.000 [get_ports clk]

## Reset on the centre push button (BTNC).
set_property PACKAGE_PIN U18 [get_ports rst]
set_property IOSTANDARD LVCMOS33 [get_ports rst]

## LED0.
set_property PACKAGE_PIN U16 [get_ports led]
set_property IOSTANDARD LVCMOS33 [get_ports led]
