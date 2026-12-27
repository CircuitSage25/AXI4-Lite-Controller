# AXI4-Lite register peripheral

[![Verilog RTL](assets/verilog.svg)](rtl/design.v) [![RTL and gate-level regression](https://github.com/CircuitSage25/AXI4-Lite-Controller/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/CircuitSage25/AXI4-Lite-Controller/actions/workflows/verify.yml)

Write address and data can arrive in either order. This peripheral buffers them independently, applies byte enables once, and holds each response until the manager accepts it.

[**Verilog RTL**](rtl/design.v) · [SystemVerilog bench](tb/bench.sv) · [Verification results](results/summary.txt) · [Synthesis report](results/synthesis.txt)

## Simulation result

The write and read overlap. The first read sees the old word, then readback returns 1234ABCD.

![AXI4-Lite  /  write and read responses in Icarus Verilog](results/simulation.png)

The screenshot shows a window of the RTL trace with hexadecimal buses. The console reports the complete run.

## Architecture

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

## Verification

The driver supplies address first, data first and both together. It changes each payload after acceptance to expose missing buffers. A mask-based model checks all 16 strobes across four words. Each write is paired with a concurrent read and a readback. The test resets an incomplete transaction, checks invalid and unaligned offsets and stalls each response for zero to four clocks.

```text
COVER 16 strobes | 3 AW/W orders | stalled B cycles 573 | stalled R cycles 561
PASS 288 writes | 576 reads | 32 rejected writes | reset between AW and W
```

The same assertions passed in [Icarus RTL](results/rtl.log), [Verilator RTL](results/verilator.log) and [Icarus after Yosys synthesis](results/netlist.log). The regression compares the coverage and pass lines across runs. The [fault log](results/faults.txt) records three intentionally broken copies that compiled and then failed assertions. These checks measure specific scenarios and faults.

## Reproduce the tests

From a clean checkout on Ubuntu 24.04 or Debian 13, run

```sh
sudo apt-get update
sudo apt-get install -y python3 make iverilog verilator g++ yosys gtkwave
make sim                 # Icarus only
make verify              # two simulators, synthesis, netlist replay, faults and links
gtkwave build/trace.vcd  # optional interactive inspection
```

The [build scripts](scripts/) keep temporary files in `build/`. Compare `trace.vcd` with `netlist.vcd` using the bench signals. To refresh [results](results/), install Playwright in a Python virtual environment, run `python -m playwright install chromium` and then `make capture`. The [CI workflow](.github/workflows/verify.yml) checks the recorded coverage and retains logs and VCD files for seven days.

GitHub language statistics count the Verilog implementation. SystemVerilog tests and Python automation are tracked separately.

## Limits and next experiment

This is a register peripheral with limited throughput. It has no manager, bursts or access permissions. Add a formal protocol checker and back-to-back requests under sustained load. Yosys reports generic cells. The tests establish no board measurements, timing closure or physical area.

## Interview questions

What goes wrong if AWVALID and WVALID must overlap? Which response fields must remain stable under backpressure?

## References and license

[Arm AMBA AXI protocol specification](https://developer.arm.com/documentation/ihi0022/latest/) · [Yosys](https://yosyshq.readthedocs.io/projects/yosys/en/latest/) · [MIT](LICENSE) · [Engineering portfolio](https://github.com/CircuitSage25/ECE-Engineering-Portfolio)
