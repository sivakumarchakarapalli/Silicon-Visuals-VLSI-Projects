# =====================================================================
# build.tcl  -  Vivado non-project flow: RTL -> bitstream for Basys3
#   run from the folder that contains rtl/ and fpga/:
#       vivado -mode batch -source fpga/build.tcl
# =====================================================================
set part   xc7a35tcpg236-1
set top    basys3_top
set outdir ./build
file mkdir $outdir

# ---- 1. read sources + constraints (not fpga/sim_primitives.v) ----
read_verilog [glob ./rtl/*.v]
read_verilog ./fpga/basys3_top.v
read_xdc     ./fpga/basys3_fifo.xdc

# ---- 2. synthesis ----
synth_design -top $top -part $part
write_checkpoint -force $outdir/post_synth.dcp
report_utilization    -file $outdir/post_synth_util.rpt
report_timing_summary -file $outdir/post_synth_timing.rpt

# ---- 3. implementation: optimise, place, route ----
opt_design
place_design
phys_opt_design
route_design
write_checkpoint -force $outdir/post_route.dcp
report_utilization       -file $outdir/post_route_util.rpt
report_timing_summary    -file $outdir/post_route_timing.rpt
report_clock_interaction -file $outdir/clock_interaction.rpt
report_cdc -details      -file $outdir/cdc.rpt
report_bus_skew          -file $outdir/bus_skew.rpt
report_drc               -file $outdir/post_route_drc.rpt
report_power             -file $outdir/post_route_power.rpt

# stop if timing is not met
set wns [get_property SLACK [get_timing_paths -max_paths 1 -nworst 1 -setup]]
puts "Worst negative slack (setup): $wns ns"
if {$wns < 0} { error "Timing not met (WNS = $wns ns)" }

# ---- 4. bitstream (+ .bin for flash) ----
write_bitstream -force $outdir/fifo_basys3.bit
write_cfgmem -force -format bin -interface SPIx4 -size 4 \
    -loadbit "up 0x0 $outdir/fifo_basys3.bit" $outdir/fifo_basys3.bin
puts "DONE: $outdir/fifo_basys3.bit"
