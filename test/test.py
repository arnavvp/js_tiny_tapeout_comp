# SPDX-FileCopyrightText: © 2024 Tiny Tapeout
# SPDX-License-Identifier: Apache-2.0

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, Timer

# One UART bit at 115200 baud with a 50 MHz clock
CYCLES_PER_BIT = 434

# The loader's three pins are bits of ui_in
LOAD_CLK = 1 << 0
LOAD_DATA = 1 << 1
LOAD_EN = 1 << 2


def uart_program(byte):
    """A program that sends one byte over UART on uo[0], again and again."""
    return [
        0x1040,         # 0   SET uo0, high       (idle)
        0x27D0,         # 1   WAIT 2000           (gap between bytes)
        0x4000 | byte,  # 2   LOAD byte
        0x1000,         # 3   SET uo0, low        (start bit)
        0x21B0,         # 4   WAIT 432
        0x7008,         # 5   COUNT 8
        0x8000,         # 6   SHIFT OUT uo0       (next data bit)
        0x21B0,         # 7   WAIT 432
        0x3310,         # 8   JUMP 6, if not zero
        0x1040,         # 9   SET uo0, high       (stop bit)
        0x3080,         # 10  JUMP 1, always
    ]


async def load_program(dut, program, bits=512):
    """Send a program to the chip, like the demo board would.

    Short programs are filled up with NOP. The sender has its own timing (5 MHz),
    which is deliberately not lined up with the chip's clock.
    """
    program = program + [0x0000] * (32 - len(program))
    stream = [(line >> i) & 1 for line in program for i in range(15, -1, -1)]

    await Timer(3, unit="ns")
    dut.ui_in.value = LOAD_EN
    await Timer(200, unit="ns")
    for bit in stream[:bits]:
        data = LOAD_DATA if bit else 0
        dut.ui_in.value = LOAD_EN | data
        await Timer(100, unit="ns")
        dut.ui_in.value = LOAD_EN | data | LOAD_CLK
        await Timer(100, unit="ns")
    dut.ui_in.value = LOAD_EN
    await Timer(200, unit="ns")
    dut.ui_in.value = 0
    await FallingEdge(dut.clk)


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


async def expect_uart(dut, letter):
    byte = await receive_byte(dut)
    dut._log.info(f"received {byte:#04x} = {chr(byte)}")
    assert byte == ord(letter), f"expected {ord(letter):#04x}, got {byte:#04x}"


@cocotb.test()
async def test_uart_byte(dut):
    """A loaded program sends the letter A, twice in a row."""
    await start_and_reset(dut)
    dut.rst_n.value = 1
    await load_program(dut, uart_program(ord("A")))
    await expect_uart(dut, "A")
    await expect_uart(dut, "A")


@cocotb.test()
async def test_uart_timing(dut):
    """Every bit lasts exactly 434 cycles."""
    await start_and_reset(dut)
    dut.rst_n.value = 1
    await load_program(dut, uart_program(ord("A")))
    await wait_for_tx(dut, 1)
    await wait_for_tx(dut, 0)

    # A = 0x41. On the wire: start 0, then 1 0 0 0 0 0 1 0, then stop 1.
    # Equal bits in a row join up, so TX stays at each level for this many bits:
    bits = []
    for next_level in [1, 0, 1, 0, 1]:
        bits.append(await wait_for_tx(dut, next_level) / CYCLES_PER_BIT)
    dut._log.info(f"length of each level, in bits: {bits}")
    assert bits == [1, 1, 5, 1, 1], f"wrong bit lengths: {bits}"


@cocotb.test()
async def test_reprogram(dut):
    """Loading a second program replaces the first, without a reset."""
    await start_and_reset(dut)
    dut.rst_n.value = 1
    await load_program(dut, uart_program(ord("A")))
    await expect_uart(dut, "A")
    await load_program(dut, uart_program(ord("Z")))
    await expect_uart(dut, "Z")


@cocotb.test()
async def test_every_line(dut):
    """All 32 lines are stored in the right place, and line 31 leads back to line 0."""
    await start_and_reset(dut)
    dut.rst_n.value = 1

    # 16 pairs of: SET uo0 toggle, WAIT n. Every wait is different.
    waits = [(7 * i) % 16 + 1 for i in range(16)]
    program = []
    for n in waits:
        program += [0x10C0, 0x2000 | n]
    await load_program(dut, program)

    await wait_for_tx(dut, 1)
    gaps = []
    for i in range(32):
        gaps.append(await wait_for_tx(dut, i % 2))
    expected = [n + 1 for n in waits] * 2  # WAIT n, plus 1 cycle for SET
    assert gaps == expected, f"expected {expected}, got {gaps}"


@cocotb.test()
async def test_incomplete_program(dut):
    """The processor stays stopped before loading, and if one bit is missing."""
    await start_and_reset(dut)
    dut.rst_n.value = 1
    program = [0x10C0, 0x3000]  # toggle uo0 for ever

    for bits in (0, 511):
        if bits:
            await load_program(dut, program, bits)
        for _ in range(100):
            await FallingEdge(dut.clk)
            assert dut.uo_out.value == 0, f"the chip ran after only {bits} bits"

    # A complete load after the interrupted one starts again from line 0
    await load_program(dut, uart_program(ord("C")))
    await expect_uart(dut, "C")
