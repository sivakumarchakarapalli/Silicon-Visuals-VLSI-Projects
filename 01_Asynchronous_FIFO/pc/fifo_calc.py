#!/usr/bin/env python3
"""FIFO depth and synchroniser MTBF calculator (same maths as the guide).

  python pc/fifo_calc.py depth --fw 100 --fr 50 --burst 120
  python pc/fifo_calc.py depth --fw 80 --wduty 0.5 --fr 50 --rduty 0.25 --burst 80
  python pc/fifo_calc.py mtbf --fclk 1000 --fdata 250 --stages 2 --tsu 0.3

depth: the writer pushes a burst of B words at fw*wduty words/us; the reader
pops at fr*rduty words/us but only starts (SYNC+1) read cycles after the
first write, because the write pointer has to cross the synchroniser and the
empty flag is registered.  depth = B - words read during the burst.

mtbf: MTBF = exp(tr / tau) / (T0 * fclk * fdata), with tr = (stages-1) * Tclk - tsu.
tau and T0 come from your flop's characterisation; the defaults are only
illustrative, so quote the method, not the number.
"""
import argparse, math

def depth(fw, fr, burst, wduty=1.0, rduty=1.0, sync=2):
    t_burst = burst / (fw * wduty)                 # us
    t_late = (sync + 1) / fr                       # us before the first read can happen
    reads = max(0, math.floor((t_burst - t_late) * fr * rduty + 1e-9))
    need = max(1, burst - reads)
    return t_burst, t_late, reads, need, 1 << (need - 1).bit_length()

def mtbf(fclk, fdata, tau_ps, t0_ps, stages=2, tsu_ns=0.5):
    tr = (stages - 1) * 1e3 / fclk - tsu_ns        # ns
    rate = (t0_ps * 1e-12) * (fclk * 1e6) * (fdata * 1e6)
    return tr, (tr * 1e3 / tau_ps) / math.log(10) - math.log10(rate)   # log10(MTBF in s)

def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sp = ap.add_subparsers(dest="cmd", required=True)
    d = sp.add_parser("depth")
    d.add_argument("--fw", type=float, required=True, help="write clock, MHz")
    d.add_argument("--fr", type=float, required=True, help="read clock, MHz")
    d.add_argument("--burst", type=int, required=True, help="words in the burst")
    d.add_argument("--wduty", type=float, default=1.0, help="writes per write cycle during the burst")
    d.add_argument("--rduty", type=float, default=1.0, help="reads per read cycle")
    d.add_argument("--sync", type=int, default=2, help="synchroniser stages")
    m = sp.add_parser("mtbf")
    m.add_argument("--fclk", type=float, required=True, help="destination clock, MHz")
    m.add_argument("--fdata", type=float, required=True, help="rate the input toggles, MHz")
    m.add_argument("--tau", type=float, default=20.0, help="resolution time constant, ps (illustrative)")
    m.add_argument("--t0", type=float, default=100.0, help="metastability window, ps (illustrative)")
    m.add_argument("--stages", type=int, default=2)
    m.add_argument("--tsu", type=float, default=0.5, help="setup + clk-to-q budget, ns")
    a = ap.parse_args()
    if a.cmd == "depth":
        tb, tl, r, need, p2 = depth(a.fw, a.fr, a.burst, a.wduty, a.rduty, a.sync)
        if a.fr * a.rduty >= a.fw * a.wduty:
            print("reader is at least as fast as the writer: only the start-up latency needs room")
        print(f"burst lasts {tb*1e3:.1f} ns; reader starts {tl*1e3:.1f} ns late and pops {r} words meanwhile")
        print(f"minimum depth {need} words -> use {p2} (Gray pointers need a power of two)")
    else:
        tr, lg = mtbf(a.fclk, a.fdata, a.tau, a.t0, a.stages, a.tsu)
        yrs = lg - math.log10(3.156e7)
        print(f"resolution time {tr:.2f} ns -> MTBF = 10^{lg:.1f} s = 10^{yrs:.1f} years"
              + (f" ({10**yrs:.3g} years)" if yrs < 6 else ""))

if __name__ == "__main__":
    main()
