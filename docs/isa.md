# Instruction set

**Status: draft.** This describes the planned design. Nothing here is built in Verilog yet.

The chip runs a small program of up to 32 instructions, numbered 0 to 31. The instructions know
nothing about UART, SPI or I2C. Each protocol is a program.

## Basics

- Every instruction is 16 bits. The top 4 bits (the opcode) say which instruction it is.
- Every instruction takes **1 clock cycle**, except the ones that wait.
- After each instruction the chip moves to the next line, unless a `JUMP` sends it elsewhere.
  After line 31 it goes back to line 0.
- Unused bits must be 0, so they can be given a meaning later.
- Unknown opcodes do nothing for 1 cycle.

After reset: the program starts at line 0, all `uo` pins are low, and all `uio` pins are released.

### Registers

| Name | Size | Purpose |
|---|---|---|
| Program counter | 5 bits | The current line |
| Wait counter | 12 bits | Used inside `WAIT` |
| Loop counter | To be decided | Set by `COUNT`, used by `JUMP` |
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
| 7 | `COUNT` | Set the loop counter | 1 | To be decided |
| 8 | `SHIFT OUT` | Send one bit to a pin | 1 | To be decided |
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

## Example: blink a pin

| Line | Instruction | Binary | Hex |
|---|---|---|---|
| 0 | `SET uo0, toggle` | `0001 0000 11 000000` | `10C0` |
| 1 | `WAIT 4` | `0010 000000000100` | `2004` |
| 2 | `JUMP 0, always` | `0011 00000 000 0000` | `3000` |

The loop takes 1 + 4 + 1 = 6 cycles, so `uo[0]` flips every 6 cycles.

## Still to decide

- **Long waits.** At 50 MHz, one bit at 9600 baud is about 5208 cycles, more than `WAIT` can hold.
  Plan: a clock divider that makes each `WAIT` count last several cycles.
- **Bit order.** UART sends the lowest bit first; SPI and I2C usually send the highest first.
- **Open-drain output.** For I2C, `SHIFT OUT` must release the pin for a 1 instead of driving it high.
- **Program loading.** Plan: an SPI-style input on three `ui` pins while the processor is stopped.
  The same pins could also fill the holding register used by `GET`.
