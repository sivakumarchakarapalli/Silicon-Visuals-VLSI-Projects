# Asynchronous FIFO: extension

- rtl/          synthesisable design: async_fifo (top), afifo_wptr, afifo_rptr,
                afifo_mem, cdc_sync (Gray-pointer synchroniser), reset_sync
- tb/           tb_async_fifo.v: self-checking random testbench (scoreboard,
                flag/count/Gray checks, mid-test reset, metastability model)
                tb_wave.v: short directed run used for the guide's waveforms
- fpga/         Basys3 stress test (MMCM 100 / 84.7 MHz), XDC with CDC
                constraints, Vivado build/program Tcl, board testbench,
                sim_primitives.v (simulation stand-ins for MMCME2_BASE and BUFG)
- pc/           fifo_calc.py: FIFO depth and synchroniser MTBF calculator
- experiments/  original/      your code as pasted (+ probe.v that logs the hang)
                minfix/        your code with the one-line full fix
                binary_sync/   the extension with BINARY pointers (why Gray matters)
                tb_orig_random.v  random test for your port list
- logs/         results of every run (Icarus Verilog 12, Yosys 0.33)

Simulate:  sh run_sim.sh                 (SEED=7 N=50000 sh run_sim.sh)
One run:   iverilog -g2005 -DCDC_RANDOM -o sim tb/tb_async_fifo.v rtl/*.v
           vvp sim +WPER=10000 +RPER=10010 +JIT=300 +TRUST
Build:     vivado -mode batch -source fpga/build.tcl
Program:   vivado -mode batch -source fpga/program.tcl
Depth:     python pc/fifo_calc.py depth --fw 100 --fr 50 --burst 120

Vivado synthesis, implementation and programming have not been run yet.
