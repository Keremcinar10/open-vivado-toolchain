## Basys 3 constraints for the two-clock test design (cdc_blink), written the Vivado way:
## Digilent -dict form, named clocks, clock groups and DRC properties. xdc_translate.cmake turns
## this into what nextpnr-xilinx applies; the clock groups and CFGBVS/CONFIG_VOLTAGE lines become
## notes in the report (no warning, accepted under FPGA_XDC_STRICT=ON).

## 100 MHz oscillator.
set_property -dict { PACKAGE_PIN W5   IOSTANDARD LVCMOS33 } [get_ports clk]
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports clk]

## Second, unrelated clock from outside, on Pmod JB pin 1 (e.g. a function generator).
set_property -dict { PACKAGE_PIN A14  IOSTANDARD LVCMOS33 } [get_ports clk_b]
create_clock -name ext_clk -period 8.00 [get_ports clk_b]

## The two clocks are asynchronous: only the synchronizer crosses between them.
set_clock_groups -asynchronous -group [get_clocks sys_clk_pin] -group [get_clocks ext_clk]

## Reset on BTNC, LED0 = domain A, LED1 = domain B.
set_property -dict { PACKAGE_PIN U18  IOSTANDARD LVCMOS33 } [get_ports rst]
set_property -dict { PACKAGE_PIN U16  IOSTANDARD LVCMOS33 } [get_ports {led[0]}]
set_property -dict { PACKAGE_PIN E19  IOSTANDARD LVCMOS33 } [get_ports {led[1]}]

## Configuration bank voltage (Vivado DRC only).
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
