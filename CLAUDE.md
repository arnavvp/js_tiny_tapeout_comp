# Protocol Emulator ASIC (Jane Street x Tiny Tapeout)

Competition entry: a small, **reprogrammable** chip that speaks communication protocols in
software. **Submission deadline: 2027-01-18, 23:59 AoE.**

## Working with the owner
- This is their first chip design contest. Explain things in simple terms and define jargon.
- Before changing files, say what will change and what effect it has, then wait for a go-ahead.
- Ask before committing or pushing. The repo is public.

## The goal
The chip is a tiny processor whose instructions read pins, drive pins, shift bits and wait an
exact number of cycles. The protocol lives in the program, not in the hardware.

- **Do not build fixed UART/SPI/I2C blocks.** The rules say that misses the point.
- Main judging question: could a program written after fabrication speak a protocol nobody planned for?
- Use the RP2040 PIO and TI PRU as inspiration only. The architecture must be our own.

Protocols, in order: UART (common baud rates), SPI (modes 0-3), I2C (100 and 400 kHz), then one
extra such as PS/2 if time allows. USB and Ethernet are out of scope for the current plan.

## Current state
Check the files before relying on this section, and update it when it changes.
- The processor runs `SET`, `WAIT`, `JUMP`, `LOAD`, `COUNT` and `SHIFT OUT`, on `uo` pins only.
- Programs are loaded over `ui[0..2]`. See "Loading a program" in `docs/isa.md`.
- `test/test.py` loads a program that sends a byte over UART.
- `docs/isa.md` describes the full planned instruction set and what is still undecided.
- Not built yet: `uio` pins, pin jumps, the other instructions, the assembler.

## Repo map
| Path | Purpose |
|---|---|
| `info.yaml` | Project settings, source file list, pin names |
| `src/project.v` | Top level: connects the pins, loader, memory and processor |
| `src/cpu.v` | The processor: decoder and all instructions |
| `src/loader.v` | Receives a program from outside |
| `src/program_memory.v` | 32 lines of 16 bits |
| `docs/isa.md` | Instruction set |
| `src/config.json` | Layout tool settings. `CLOCK_PERIOD` is in ns |
| `test/` | cocotb tests (`test.py`), testbench (`tb.v`), `Makefile` |
| `docs/info.md` | Datasheet page |
| `.github/workflows/` | CI builds: test, docs, gds. `fpga` is manual only |

## Things that must stay in sync
- **Top module name**: `info.yaml` (`top_module`), `src/project.v` and `test/tb.v`. It must start with `tt_um_`.
- **Source files**: `source_files` in `info.yaml` and `PROJECT_SOURCES` in `test/Makefile`.
- **Clock**: `clock_hz` in `info.yaml` and `CLOCK_PERIOD` in `src/config.json` (50 MHz = 20 ns).
- **Instruction set**: the Verilog decoder, the assembler and the docs.

## Do not change
- `yaml_version`, or the number of pins in `info.yaml` (leave unused pins blank).
- The top module's port list.
- Anything below the "DO NOT CHANGE" line in `src/config.json`.
- `.github/workflows/`, unless there is a specific reason.

## Hardware rules
- Process: IHP 130 nm CMOS5L. Size: 8x4 tiles, about 1 mm2. Rough budget: 1K cells per tile, 32K total.
- Pins: 8 inputs (`ui_in`), 8 outputs (`uo_out`), 8 bidirectional (`uio_*`), plus `clk` and `rst_n`.
- `uio_oe`: 1 = output, 0 = input. Drive every output; assign unused ones to 0.
- I2C is open-drain: only pull low or release, never drive high. Pull-ups are external.
- Flip-flops power up unknown. Reset control state with `rst_n`; never rely on `initial` blocks.
- Pass external inputs through a two-flop synchronizer before using them.
- The design loses all state when deselected, so programs must be reloadable from outside.
- Large memories built from flip-flops use a lot of area. IHP SRAM macros are allowed.
- Keep `` `default_nettype none `` at the top of each Verilog file.

## Commands
Simulation needs Icarus Verilog and the packages in `test/requirements.txt`. CI uses Python 3.11.

```sh
brew install icarus-verilog
python3 -m venv .venv && source .venv/bin/activate   # .venv is not in .gitignore yet
pip install -r test/requirements.txt

cd test && make -B                                   # run the tests
python -m cocotb_tools.check_results results.xml     # make can exit 0 even when tests fail
```

The layout is built by the `gds` workflow on GitHub after a push. It also runs precheck and the
gate-level tests.

## Testing expectations
- Every instruction gets its own test. Every protocol program gets an end-to-end test.
- Check protocols against an independent model of the other device, including exact timing.
- Tests also run on the gate-level netlist, so check pins, not internal signals.
- Never weaken a test to make it pass. Report failures plainly.

## What must be submitted
1. RTL and tests
2. A passing GDS build and precheck
3. Architecture and instruction set docs
4. Assembler with example programs for each protocol
5. Write-up of the verification approach, including **how AI tools were used**. It is weighted
   heavily, so record design decisions and AI use as the work happens.

## Links
- Competition: https://tinytapeout.com/competitions/jane-street-tt-protocol-emulator/
- Rules and FAQ: https://blog.janestreet.com/protocol-emulator-asic-competition/
- Pinouts: https://tinytapeout.com/specs/pinouts/
- Testing guide: https://tinytapeout.com/hdl/testing/
- SRAM example: https://github.com/TinyTapeout/ttihp-cmos5l-sram-example
- Questions: https://tinytapeout.com/discord or asic-competition@janestreet.com
