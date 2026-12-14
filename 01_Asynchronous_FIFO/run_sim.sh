#!/bin/sh
# Every simulation in the guide (Icarus Verilog 12). Logs go to logs/.
# Vivado xsim users: add rtl/ and tb/ files to a simulation set instead,
# and define CDC_RANDOM in the simulation settings for the metastability runs.
set -e
cd "$(dirname "$0")"
mkdir -p logs
RTL="rtl/cdc_sync.v rtl/reset_sync.v rtl/afifo_mem.v rtl/afifo_wptr.v rtl/afifo_rptr.v rtl/async_fifo.v"
BIN="rtl/cdc_sync.v rtl/afifo_mem.v experiments/binary_sync/afifo_wptr.v experiments/binary_sync/afifo_rptr.v rtl/async_fifo.v"
N=${N:-20000}
SEED=${SEED:-1}

run() {  # run <log> <defines/params> <sources> -- <plusargs>
    log=$1; shift; opts=$1; shift; srcs=$1; shift
    iverilog -g2005 $opts -o logs/sim tb/tb_async_fifo.v $srcs
    vvp -n logs/sim +SEED=$SEED +N=$N "$@" | grep -v '\$finish' | tee -a logs/$log
}

echo "== 1. regression: clock ratios, depths, metastability model =="
rm -f logs/regression.log
run regression.log ""                     "$RTL" +WPER=10000 +RPER=14000             # your clocks
run regression.log ""                     "$RTL" +WPER=4000  +RPER=23000             # fast writer
run regression.log ""                     "$RTL" +WPER=31000 +RPER=7000              # fast reader
run regression.log "-DCDC_RANDOM"         "$RTL" +WPER=10000 +RPER=10010 +JIT=300    # edges sliding past each other
run regression.log "-DCDC_RANDOM"         "$RTL" +WPER=10000 +RPER=37000 +JIT=900 +TRUST
run regression.log "-DCDC_RANDOM"         "$RTL" +WPER=6100  +RPER=6000  +JIT=500 +TRUST
run regression.log "-DCDC_RANDOM -Ptb_async_fifo.AW=1" "$RTL" +WPER=10000 +RPER=10010 +JIT=300
run regression.log "-DCDC_RANDOM -Ptb_async_fifo.AW=2" "$RTL" +WPER=10000 +RPER=10010 +JIT=300
run regression.log "-DCDC_RANDOM -Ptb_async_fifo.AW=5" "$RTL" +WPER=10000 +RPER=10010 +JIT=300 +TRUST
run regression.log "-DCDC_RANDOM -Ptb_async_fifo.AW=4 -Ptb_async_fifo.SYNC=3" "$RTL" +WPER=9000 +RPER=13000 +JIT=400
run regression.log "-DCDC_RANDOM -Ptb_async_fifo.DW=32" "$RTL" +WPER=5000 +RPER=5003 +JIT=200 +TRUST

echo "== 2. why Gray: the same FIFO sending BINARY pointers =="
rm -f logs/binary_sync.log
run binary_sync.log ""             "$BIN" +WPER=10000 +RPER=10010 +JIT=300 +NOGRAY +TRUST
run binary_sync.log "-DCDC_RANDOM" "$BIN" +WPER=10000 +RPER=10010 +JIT=300 +NOGRAY +TRUST

echo "== 3. board wrapper (MMCM model, switches, buttons) =="
iverilog -g2005 -o logs/sim fpga/tb_basys3.v fpga/basys3_top.v fpga/sim_primitives.v $RTL
vvp -n logs/sim | grep -v '\$finish' | tee logs/tb_basys3.log

echo "== 4. YOUR design, exactly as written =="
iverilog -g2005 -o logs/sim experiments/original/async_fifo.v experiments/original/async_fifo_TB.v experiments/original/probe.v
# This one never finishes on its own: simulation time stops at 430 ns.
if ! timeout 20 vvp -n logs/sim > logs/original.log 2>&1; then
    echo "HANG: vvp still running after 20 s of wall-clock time and was killed. Simulation time never passed the last line above (even \$finish cannot end a time step that never settles)." >> logs/original.log
fi
grep -v 'VCD info' logs/original.log

echo "== 5. YOUR design with the one-line fix: your testbench, then a random test =="
iverilog -g2005 -o logs/sim experiments/minfix/async_fifo.v experiments/original/async_fifo_TB.v
vvp -n logs/sim | grep -v '\$finish\|VCD info' | tee logs/minfix_your_tb.log
iverilog -g2005 -o logs/sim experiments/tb_orig_random.v experiments/minfix/async_fifo.v
vvp -n logs/sim +SEED=$SEED +N=$N | grep -v '\$finish' | tee logs/minfix_random.log

rm -f logs/sim async_fifo.vcd
echo "== summary =="
grep -h RESULT logs/regression.log logs/binary_sync.log logs/tb_basys3.log logs/minfix_random.log | sort | uniq -c
