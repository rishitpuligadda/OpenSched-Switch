# OpenSched-Switch

A parameterizable switch core for exploring packet scheduling in hardware, from simulation to RTL to physical design.

OpenSched Switch is a research-scale network switch core that explores how packets are queued, scheduled, and forwarded at high speed. Every block is plain Verilog-2005, has a self-checking testbench, and has been taken through synthesis and static timing analysis on sky130.

## Architecture

```
            +-----------+
 in 0 ----> | VOQ stage |--+                                   +-----------------+
            +-----------+  |   +---------+   +----------+  reg |  egress 0       |--> out 0
 in 1 ----> | VOQ stage |--+-->| crossbar|-->| register |----->|  class queues   |
            +-----------+  |   +----^----+   +----------+      |  + picker       |
 in N-1 --> | VOQ stage |--+        |                           +-----------------+
            +-----+-----+           | match                          ...
                  | req       +-----+-----+
                  +---------->|   iSLIP   |
                              | scheduler |
                              +-----------+
```

Block diagram of the synthesized switch with N = 4, generated from the RTL with Yosys:

![switch_top block diagram](synthesis/schematic/switch_top.png)

1. **VOQ stage.** Each input port keeps one FIFO per output port (virtual output queues), which removes head-of-line blocking.
2. **iSLIP scheduler.** A single-iteration, pipelined iSLIP matching. Per output a round-robin grant arbiter, per input a round-robin accept arbiter. Pointers advance only on accepted grants, which desynchronizes them under load. A match appears two clocks after the request.
3. **Crossbar.** Purely combinational, driven by the match vector, followed by a register stage.
4. **Egress.** One instance per output port. Eight class queues, a strict-priority picker, and an `out_ready` / `out_valid` handshake toward the output link.

A cell is an opaque `WIDTH`-bit word. The class is `cell[2:0]` (the low bits). Class 0 is the most urgent, and the direction can be flipped with the `LSB_HIGH` parameter.

## Modules

| File | Purpose |
|---|---|
| `rtl/rr_arbiter.v` | Round-robin arbiter with a rotating pointer |
| `rtl/sync_fifo.v` | Synchronous FIFO with a registered head cell, bypass, and registered `empty`, `full`, `count` flags |
| `rtl/voq_stage.v` | N virtual output queues for one input port |
| `rtl/islip_sched.v` | Pipelined single-iteration iSLIP scheduler |
| `rtl/crossbar.v` | N by N crossbar with per-output valid |
| `rtl/egress_queues.v` | One FIFO per class, one-hot pop, AND-OR head mux |
| `rtl/priority_picker.v` | Strict-priority one-hot picker, direction set by `LSB_HIGH` |
| `rtl/egress_top.v` | Queues plus picker plus `out_ready` gating and `out_valid` |
| `rtl/switch_top.v` | The full switch |

## Parameters of `switch_top`

| Parameter | Default | Meaning |
|---|---|---|
| `N` | 4 | Number of ports |
| `WIDTH` | 16 | Cell width in bits (low 3 bits are the class) |
| `DEPTH` | 8 | Depth of each VOQ |
| `CLASSES` | 8 | Number of egress classes |
| `EGRESS_DEPTH` | 8 | Depth of each egress class queue |
| `LSB_HIGH` | 1 | 1 means class 0 is the highest priority |

`DEPTH` and `EGRESS_DEPTH` must be powers of two.

## Interface

| Port | Direction | Meaning |
|---|---|---|
| `in_valid[N]`, `in_dst`, `in_data` | in | One cell per port per cycle, with its destination |
| `out_ready[N]` | in | The output link can accept a cell this cycle |
| `out_valid[N]`, `out_data` | out | A cell leaves this cycle, valid only while `out_valid` is high |
| `overflow[N]` | out | The input cell was dropped because its VOQ was full |
| `drop[N]` | out | An arriving cell was dropped because its egress class queue was full |

A cell is handed over only in a cycle where `out_ready` and `out_valid` are both high. When `out_ready` is low, nothing leaves and `out_data` is zero.

## Verification

Every module has a self-checking testbench in `tb/`, with a reference model, injected-bug checks during development, and coverage counters that fail the run if a corner case is never reached.

| Testbench | What it checks |
|---|---|
| `tb_rr_arbiter.v` | One-hot grants, fairness, pointer rotation |
| `tb_sync_fifo.v` | Cycle-accurate model across sizes, bypass, full, empty, simultaneous read and write |
| `tb_voq_stage.v` | Per-destination routing and ordering, overflow |
| `tb_islip_sched.v` | One match per row and column, matches only where requested, no starvation |
| `tb_egress_queues.v` | Per-class queues, class decode, drop, one-hot pop |
| `tb_priority_picker.v` | Exhaustive up to 8 classes, random above, both directions |
| `tb_egress_top.v` | Strict priority, `out_ready` stalls, drops |
| `tb_switch_top.v` | End to end: correct output port, order within each flow, class priority at every output, the `out_ready` / `out_valid` handshake, and exact cell accounting including a reset test |

Each module has a script in `simulation/` that builds and runs its testbench with Verilator.

| Script | Runs |
|---|---|
| `rr_arb.sh` | `tb_rr_arbiter.v` |
| `fifo.sh` | `tb_sync_fifo.v` |
| `voq.sh` | `tb_voq_stage.v` |
| `islip.sh` | `tb_islip_sched.v` |
| `egress_queues.sh` | `tb_egress_queues.v` |
| `prio_pick.sh` | `tb_priority_picker.v` |
| `egress_top.sh` | `tb_egress_top.v` |
| `switch_top.sh` | `tb_switch_top.v` (the whole switch) |

Run a script from inside `simulation/`, for example `cd simulation && ./switch_top.sh`. The testbenches also run under Icarus Verilog with `-g2005`.

## Repository layout

```
python/      Python simulator for early architecture exploration
rtl/         Synthesizable Verilog-2005
tb/          Self-checking testbenches
simulation/  Verilator build and run scripts
synthesis/   Yosys scripts, OpenROAD scripts, netlists, schematics
sta/         OpenSTA scripts, SDC constraints, reports
```

## Physical design results

Synthesized with Yosys and sized with OpenROAD, then analyzed with OpenSTA on sky130_fd_sc_hd. Clock 200 MHz (5 ns), with 0.8 ns input and output delay and 0.25 ns clock uncertainty. Full switch with egress, N = 4.

| Corner | Check | Slack |
|---|---|---|
| SS, 100 C, 1.60 V | setup | +0.248 ns |
| TT, 25 C, 1.80 V | setup | +1.643 ns |
| FF, -40 C, 1.95 V | hold | +0.022 ns |

Timing was closed through RTL changes, not only tool sizing:
- Registered `empty`, `full` and `count` flags in the FIFO.
- A registered FIFO head cell, which removed the memory read mux from the output path.
- Next-state `empty` and `full` computed from the registered count, so late inputs pass through only a couple of gates.
- A register stage after the crossbar.

The setup slack of the slow corner went from -0.74 ns to met through those changes. The critical path at the slow corner runs from an egress `empty` flag through the priority picker and head mux to an output. Only the worst path per corner is reported, so the real limit for the whole design is lower than the per-path estimate suggests.

Synthesis scripts are in `synthesis/yosys_scripts/` and the post-synthesis sizing scripts are in `synthesis/openroad_scripts/`. The STA scripts, constraints and per-module reports (setup and hold at 200 MHz) are in `sta/`.

## Status and roadmap

Done:
- Python simulator in `python/switch_sim.py` (head-of-line blocking, VOQ with parallel iterative matching)
- VOQs, pipelined iSLIP, crossbar, egress class queues, strict priority, backpressure
- Self-checking testbenches and three-corner timing closure at N = 4

Planned:
- Deficit round robin among the lower classes, with a configurable strict and DRR split
- A swappable PIFO-based egress variant
- Optional telemetry
- Timing at N = 8 and 16
- Multiple iSLIP iterations and an internal speedup study
- iSLIP, bursty traffic and load sweeps in the Python simulator

## Known limitations

- One iSLIP iteration. Throughput under saturated uniform traffic is below the textbook 100 percent because the pipeline updates pointers two cycles late.
- No backpressure toward the inputs. A full VOQ or egress class queue drops the arriving cell and raises a flag.
- Strict priority is unfair by design. Low classes can starve until DRR is added.
- Tested at N = 2, 4 and 8, with timing results at N = 4.
