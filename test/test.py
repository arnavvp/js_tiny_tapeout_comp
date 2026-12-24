# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

# One UART bit at 115200 baud with a 50 MHz clock
CYCLES_PER_BIT = 434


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


async def wait_for_tx(dut, level):
    """Wait until TX (uo_out[0]) is at this level. Return how many cycles it took."""
    for cycles in range(10000):
        if int(dut.uo_out.value) & 1 == level:
            return cycles
        await FallingEdge(dut.clk)
    assert False, f"TX never became {level}"


async def receive_byte(dut):
    """A simple UART receiver: read each bit in the middle."""
    await wait_for_tx(dut, 1)
    await wait_for_tx(dut, 0)  # start bit begins
    await ClockCycles(dut.clk, CYCLES_PER_BIT // 2, rising=False)
    assert int(dut.uo_out.value) & 1 == 0, "start bit is too short"

    byte = 0
    for i in range(8):  # lowest bit first
        await ClockCycles(dut.clk, CYCLES_PER_BIT, rising=False)
        byte |= (int(dut.uo_out.value) & 1) << i

    await ClockCycles(dut.clk, CYCLES_PER_BIT, rising=False)
    assert int(dut.uo_out.value) & 1 == 1, "stop bit is not high"
    return byte


@cocotb.test()
async def test_uart_byte(dut):
    """The chip sends the letter A, twice in a row."""
    await start_and_reset(dut)
    dut.rst_n.value = 1
    for _ in range(2):
        byte = await receive_byte(dut)
        dut._log.info(f"received {byte:#04x} = {chr(byte)}")
        assert byte == ord("A"), f"expected 0x41, got {byte:#04x}"


@cocotb.test()
async def test_uart_timing(dut):
    """Every bit lasts exactly 434 cycles."""
    await start_and_reset(dut)
    dut.rst_n.value = 1
    await wait_for_tx(dut, 1)
    await wait_for_tx(dut, 0)

    # A = 0x41. On the wire: start 0, then 1 0 0 0 0 0 1 0, then stop 1.
    # Equal bits in a row join up, so TX stays at each level for this many bits:
    bits = []
    for next_level in [1, 0, 1, 0, 1]:
        bits.append(await wait_for_tx(dut, next_level) / CYCLES_PER_BIT)
    dut._log.info(f"length of each level, in bits: {bits}")
    assert bits == [1, 1, 5, 1, 1], f"wrong bit lengths: {bits}"
