# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

# The blink program is: SET uo0 toggle (1 cycle), WAIT 4 (4 cycles), JUMP 0 (1 cycle)
CYCLES_PER_FLIP = 1 + 4 + 1


async def start_and_reset(dut):
    """Start a 50 MHz clock, then hold the chip in reset for 10 cycles."""
    cocotb.start_soon(Clock(dut.clk, 20, unit="ns").start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    # The chip changes on rising edges, so the test acts on falling edges.
    await FallingEdge(dut.clk)


@cocotb.test()
async def test_reset(dut):
    """During reset, uo pins are low and uio pins are released."""
    await start_and_reset(dut)
    assert dut.uo_out.value == 0
    assert dut.uio_oe.value == 0


@cocotb.test()
async def test_blink(dut):
    """uo_out[0] flips at exact intervals, and the other uo pins stay low."""
    await start_and_reset(dut)
    dut.rst_n.value = 1

    # Look at the pins once per clock cycle
    samples = []
    for _ in range(200):
        await FallingEdge(dut.clk)
        samples.append(int(dut.uo_out.value))

    assert all(s in (0, 1) for s in samples), "a pin other than uo_out[0] changed"
    assert samples[0] == 1, "the first instruction should set uo_out[0] high"

    # Find the cycles where uo_out[0] flipped, and measure the gaps between them
    flips = [i for i in range(1, len(samples)) if samples[i] != samples[i - 1]]
    gaps = [later - earlier for earlier, later in zip(flips, flips[1:])]
    dut._log.info(f"cycles between flips: {gaps}")

    assert len(gaps) >= 5, "uo_out[0] is not blinking"
    assert all(gap == CYCLES_PER_FLIP for gap in gaps), (
        f"expected {CYCLES_PER_FLIP} cycles between flips, got {gaps}"
    )
