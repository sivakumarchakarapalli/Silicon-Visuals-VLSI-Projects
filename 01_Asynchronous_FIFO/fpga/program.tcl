# =====================================================================
# program.tcl  -  load the bitstream into the Basys3 over USB-JTAG
#   board plugged in, power switch ON, then:
#       vivado -mode batch -source fpga/program.tcl
# This loads volatile SRAM config (lost on power-off). For flash, see
# the "make it permanent" step in the guide.
# =====================================================================
open_hw_manager
connect_hw_server -allow_non_jtag
open_hw_target
set dev [lindex [get_hw_devices xc7a35t_0] 0]
current_hw_device $dev
refresh_hw_device -update_hw_probes false $dev
set_property PROGRAM.FILE {./build/fifo_basys3.bit} $dev
program_hw_devices $dev
puts "Programmed [get_property PART $dev]"
close_hw_target
disconnect_hw_server
close_hw_manager
