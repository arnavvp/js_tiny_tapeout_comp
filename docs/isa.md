# Instruction set

**Status: draft.** This describes the planned design. Only part of it is built in Verilog so far;
see `src/project.v`.

The chip runs a small program of up to 32 instructions, numbered 0 to 31. The instructions know
nothing about UART, SPI or I2C. Each protocol is a program.

## Basics

- Every instruction is 16 bits. The top 4 bits (the opcode) say which instruction it is.
- Every instruction takes **1 clock cycle**, except the ones that wait.
- After each instruction the chip moves to the next line, unless a `JUMP` sends it elsewhere.
  After line 31 it goes back to line 0.
- Unused bits must be 0, so they can be given a meaning later.
- Unknown opcodes do nothing for 1 cycle.

While the chip is in reset or loading a program, all `uo` pins are low and all `uio` pins are
released. When loading finishes, the program starts at line 0.

### Registers

| Name | Size | Purpose |
|---|---|---|
| Program counter | 5 bits | The current line |
| Wait counter | 12 bits | Used inside `WAIT` |
| Loop counter | 8 bits | Set by `COUNT`, used by `JUMP` |
| Output shift register | 8 bits | Byte being sent |
| Input shift register | 8 bits | Byte being received |

### Pin numbers

| Number | Pins that can be driven (`SET`) | Pins that can be read (`JUMP`) |
|---|---|---|
| 0-7 | `uo[0]` to `uo[7]` | `ui[0]` to `ui[7]` |
| 8-15 | `uio[0]` to `uio[7]` | `uio[0]` to `uio[7]` |

Input pins pass through two flip-flops before the program sees them, so a change is seen about
2 cycles late.

## Summary

| Opcode | Instruction | Action | Cycles | Layout |
|---|---|---|---|---|
| 0 | `NOP` | Do nothing | 1 | Settled |
| 1 | `SET` | Drive or release a pin | 1 | Settled |
| 2 | `WAIT` | Pause for N cycles | N | Settled |
| 3 | `JUMP` | Go to another line | 1 | Settled |
| 4 | `LOAD` | Put a fixed byte in the output shift register | 1 | Settled |
| 5 | `GET` | Take the next byte to send, waiting if there is none | 1 or more | Settled |
| 6 | `PUT` | Hand back a received byte | To be decided | To be decided |
| 7 | `COUNT` | Set the loop counter | 1 | Settled |
| 8 | `SHIFT OUT` | Send one bit to a pin | 1 | Settled |
| 9 | `SHIFT IN` | Read one bit from a pin | 1 | To be decided |
| 10 | `WAIT PIN` | Pause until a pin is high or low | 1 or more | To be decided |
| 11-15 | - | Spare | 1 | - |

## Settled instructions

### SET

```
[ 0001 ][ pin: 4 ][ action: 2 ][ unused: 6 ]
```

| Action | Meaning |
|---|---|
| `00` | Drive low |
| `01` | Drive high |
| `10` | Release (stop driving the pin) |
| `11` | Toggle (flip the last driven value, and drive it) |

`uo` pins are always driven, so **release does nothing on pins 0-7**.

### WAIT

```
[ 0010 ][ cycles: 12 ]
```

Takes exactly `cycles` clock cycles, from 1 to 4095. `WAIT 0` takes 1 cycle, like `WAIT 1`.

### JUMP

```
[ 0011 ][ line: 5 ][ when: 3 ][ pin: 4 ]
```

| When | Jumps |
|---|---|
| `000` | Always |
| `001` | Subtract 1 from the loop counter, then jump if it is not zero |
| `010` | If the loop counter is zero (does not subtract) |
| `011` | If the pin is high |
| `100` | If the pin is low |
| `101`-`111` | Spare: never jumps |

It takes 1 cycle whether or not it jumps. `pin` is only used by `011` and `100`; otherwise it is 0.

### LOAD

```
[ 0100 ][ unused: 4 ][ byte: 8 ]
```

The byte is fixed when the program is written. Useful for values such as an I2C device address.

### GET

```
[ 0101 ][ unused: 12 ]
```

Copies the byte waiting in the holding register into the output shift register, and marks the
holding register empty. If no byte is waiting, it stays on this line until one arrives.

### COUNT

```
[ 0111 ][ unused: 4 ][ number: 8 ]
```

Puts `number` in the loop counter. With `JUMP` when `001` at the end of a loop, the loop runs
`number` times, from 1 to 255. `COUNT 0` runs it 256 times, because subtracting 1 from 0 wraps to 255.

### SHIFT OUT

```
[ 1000 ][ pin: 4 ][ order: 1 ][ open-drain: 1 ][ unused: 6 ]
```

Puts the next bit of the output shift register on the pin, then moves the remaining bits along
by one. The empty place is filled with 0.

| Field | 0 | 1 |
|---|---|---|
| Order | Lowest bit first (UART) | Highest bit first (SPI, I2C) |
| Open-drain | A 1 drives the pin high | A 1 releases the pin (I2C). Only for `uio` pins |

## Loading a program

A program is sent into the chip over three pins. It works like SPI mode 0, with the chip as the
receiver.

| Pin | Name | Purpose |
|---|---|---|
| `ui[0]` | `LOAD_CLK` | Each rising edge means "read one bit" |
| `ui[1]` | `LOAD_DATA` | The bit |
| `ui[2]` | `LOAD_EN` | High while a program is being sent |

1. With `LOAD_CLK` low, set `LOAD_EN` high. The processor stops.
2. Send all 32 lines, line 0 first, and the highest bit of each line first. That is 512 bits.
   Fill unused lines with `NOP` (`0000`).
3. For each bit: set `LOAD_DATA` while `LOAD_CLK` is low, then set `LOAD_CLK` high, then low.
4. Set `LOAD_EN` low. The processor starts at line 0.

Rules:

- `LOAD_CLK` must be at most one tenth of the chip's clock: 5 MHz at 50 MHz. Wait at least half a
  `LOAD_CLK` period after changing `LOAD_EN`, before the first bit and after the last one.
- The processor only starts after all 512 bits have arrived. If fewer arrive, it stays stopped
  until a complete program is sent. Extra bits are ignored.
- A new program can be loaded at any time, without a reset.
- The program is lost on reset or when power is removed, so it must be sent again.
- A running program can use `ui[0]` and `ui[1]` as normal inputs, but `ui[2]` must stay low.

## Example: blink a pin

| Line | Instruction | Binary | Hex |
|---|---|---|---|
| 0 | `SET uo0, toggle` | `0001 0000 11 000000` | `10C0` |
| 1 | `WAIT 4` | `0010 000000000100` | `2004` |
| 2 | `JUMP 0, always` | `0011 00000 000 0000` | `3000` |

The loop takes 1 + 4 + 1 = 6 cycles, so `uo[0]` flips every 6 cycles.

## Example: send the letter A over UART

115200 baud with a 50 MHz clock, so one bit is 434 cycles.

| Line | Instruction | Hex | Purpose |
|---|---|---|---|
| 0 | `SET uo0, high` | `1040` | Idle |
| 1 | `WAIT 2000` | `27D0` | Gap between bytes |
| 2 | `LOAD 0x41` | `4041` | The letter A |
| 3 | `SET uo0, low` | `1000` | Start bit |
| 4 | `WAIT 432` | `21B0` | |
| 5 | `COUNT 8` | `7008` | 8 data bits |
| 6 | `SHIFT OUT uo0` | `8000` | Next data bit |
| 7 | `WAIT 432` | `21B0` | |
| 8 | `JUMP 6, if not zero` | `3310` | |
| 9 | `SET uo0, high` | `1040` | Stop bit |
| 10 | `JUMP 1, always` | `3080` | Send it again |

Each data bit takes 1 (`SHIFT OUT`) + 432 (`WAIT`) + 1 (`JUMP`) = 434 cycles.

## Still to decide

- **Long waits.** At 50 MHz, one bit at 9600 baud is about 5208 cycles, more than `WAIT` can hold.
  Plan: a clock divider that makes each `WAIT` count last several cycles.
- **Bit order for `SHIFT IN`.** It needs the same choice as `SHIFT OUT`.
- **Data for `GET`.** How the outside world fills the holding register while a program runs.
