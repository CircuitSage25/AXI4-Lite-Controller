# AXI4-Lite register peripheral

[![Verilog RTL](assets/verilog.svg)](rtl/design.v) [![RTL and gate-level regression](https://github.com/CircuitSage25/AXI4-Lite-Controller/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/CircuitSage25/AXI4-Lite-Controller/actions/workflows/verify.yml)

This AXI4-Lite peripheral implements four 32-bit registers. Write address and data can arrive in either order. Each response stays valid until the manager accepts it, even when the next request is already waiting.

[**RTL · axi_regs**](rtl/design.v) · [Verilog test](tb/check_v.v) · [SystemVerilog bench](tb/bench.sv) · [Verification results](https://github.com/CircuitSage25/ECE-Engineering-Portfolio/blob/main/RTL_PROTOCOL_RESULTS.md#project-10)

## Run a Verilog-only test

With Icarus Verilog, Python 3 and Make installed, run `make verilog` from the repository root. The [runner](scripts/verilog.py) compiles the design and the standalone bench using `iverilog -g2005`. No SystemVerilog sources are needed.

The manager holds VALID high and leaves the next request stable while stalled. It writes 64 words with BREADY pulsed every fifth clock, then reads 64 words with RREADY pulsed every fourth clock. Every accepted request must receive exactly one response. The final four words are `6000003C` through `6000003F`.

```text
PASS sustained VALID | 64 writes and 64 reads | one response per request
```

[View the RTL and synthesized netlist result](results/verilog.txt)

## Simulation Results (Required)

The annotated reference below pairs the test requirements with the original simulation output.

A read on the write commit edge must see the old value. A subsequent read must return the new word, `0x1234ABCD`.

![Annotated reference for AXI4-Lite – write and read responses](results/simulation.png)

## Simulation Results (Observed)

Native GTKWave 3.3.121 capture from the Icarus Verilog simulation. Marker times are in nanoseconds and bus values are hexadecimal.

**130 ns** · The second response shows `rdata=1234ABCD` while both `rvalid` and `rready` are high.

![GTKWave capture of AXI4-Lite – write and read responses](results/gtkwave.png)

<details>
<summary>Reopen this waveform in GTKWave</summary>

After installing the project dependencies and GTKWave, run `make verify` from the repository root. Open the generated trace with the saved signal layout and marker.

```sh
gtkwave -6 -r results/gtkwave.rc build/trace.vcd results/gtkwave.gtkw
```

</details>

## Architecture and interface

```mermaid
flowchart LR
  AW[AW address] --> A[Address buffer]
  W[W data and strobes] --> D[Data buffer]
  A --> C[Commit once]
  D --> C
  C --> B[B response]
  C --> M[Four registers]
  AR[AR address] --> M
  M --> R[Registered R response]
```

`axi_regs` uses one 32-bit data port per direction, eight-bit byte addresses and active-low synchronous reset. A transfer occurs when VALID and READY are both high at the rising edge. There is one outstanding transaction per direction. The write commits on the edge after both buffers fill.

| Byte offsets | Behavior |
|---|---|
| `00`, `04`, `08`, `0C` | Four read/write words reset to zero. WSTRB bit 0 selects bits 7 through 0. A zero mask preserves the word. |
| Other offsets | SLVERR (`10`). Reads return zero. Writes leave all words intact. |

The peripheral returns OKAY (`00`) on legal accesses. A read accepted on the same edge as a write commits sees the previous value. R and B may stall independently. The design accepts PROT inputs without filtering.

## Full regression

The driver supplies address first, data first and both together. It changes each payload after acceptance to expose missing buffers. A mask-based model checks all 16 strobes across four words. Each write is paired with a concurrent read and a readback. The test resets an incomplete transaction, checks invalid and unaligned offsets and stalls each response for zero to four clocks.

```text
COVER 16 strobes | 3 AW/W orders | stalled B cycles 573 | stalled R cycles 561
PASS 288 writes | 576 reads | 32 rejected writes | reset between AW and W
```

| Check | Recorded evidence |
|---|---|
| Verilog-2005 bench | [Icarus RTL and netlist](results/verilog.txt) |
| SystemVerilog bench | [Icarus RTL](results/rtl.log) · [Verilator RTL](results/verilator.log) · [Icarus netlist](results/netlist.log) |
| Synthesis | [Yosys cell breakdown](results/synthesis.txt) · [Tool versions](results/summary.txt) |
| Fault injection | [Three detected faults](results/faults.txt) · [Mutation script](scripts/faults.py) |

Each faulty copy must compile and trigger a testbench failure. The [CI workflow](.github/workflows/verify.yml) also compares fresh results with the committed Verilog and coverage reports.

<details>
<summary><strong>Install the tools and reproduce the evidence</strong></summary>

On Ubuntu 24.04 or Debian 13, run the following from the repository root.

```sh
sudo apt-get update
sudo apt-get install -y python3 make iverilog verilator g++ yosys gtkwave
make verilog             # standalone Verilog-2005 test
make sim                 # SystemVerilog bench and RTL trace
make verify              # both benches, lint, synthesis, replay, faults and links
gtkwave -6 -r results/gtkwave.rc build/trace.vcd results/gtkwave.gtkw
```

The [scripts](scripts/) keep generated files in `build/`. Compare `trace.vcd` and `netlist.vcd` using the bench signals. To refresh the annotated reference, install Playwright in a virtual environment, run `python -m playwright install chromium` and then `make capture`. GitHub Actions keeps logs and VCDs for one week.

</details>

## Design review

**Why store write address and data separately?**

Each AXI channel transfers on its own handshake. Requiring the two VALID signals to overlap can lose a previously accepted address or data beat. Separate buffers keep the pair intact until commit.

## Limits and next experiment

This is a register peripheral with limited throughput. It has no manager, bursts or access permissions. Next, add formal channel properties for arbitrary stalls. Generic synthesis does not measure timing, physical area or board behavior.

## RTL and netlist comparison

`make verify` [compares the traces](scripts/compare.py) of all 8 monitored outputs from the first reset edge at 5 ns. It checks settled values and transition times, including X and Z bits, and reports the first difference. See `build/comparison.txt` for the interval checked. This covers the simulated inputs with zero gate delays.

## References and license

[Arm AMBA AXI protocol specification](https://developer.arm.com/documentation/ihi0022/latest/) · [Yosys](https://yosyshq.readthedocs.io/projects/yosys/en/latest/) · [MIT](LICENSE) · [Engineering portfolio](https://github.com/CircuitSage25/ECE-Engineering-Portfolio)
