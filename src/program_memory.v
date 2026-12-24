/*
 * Copyright (c) 2024 Arnav Pandit
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Program memory: give it a line number, get back the instruction on that line.
// The program is fixed for now. Later it will be loaded from outside the chip.

module program_memory (
    input  wire [4:0]  line,
    output reg  [15:0] instr
);

  // Send the letter A over UART on uo[0], again and again (115200 baud at 50 MHz)
  always @(*) begin
    case (line)
      5'd0:    instr = 16'h1040;  // SET uo0, high       (idle)
      5'd1:    instr = 16'h27D0;  // WAIT 2000           (gap between bytes)
      5'd2:    instr = 16'h4041;  // LOAD 0x41           (the letter A)
      5'd3:    instr = 16'h1000;  // SET uo0, low        (start bit)
      5'd4:    instr = 16'h21B0;  // WAIT 432
      5'd5:    instr = 16'h7008;  // COUNT 8
      5'd6:    instr = 16'h8000;  // SHIFT OUT uo0       (next data bit)
      5'd7:    instr = 16'h21B0;  // WAIT 432
      5'd8:    instr = 16'h3310;  // JUMP 6, if not zero
      5'd9:    instr = 16'h1040;  // SET uo0, high       (stop bit)
      5'd10:   instr = 16'h3080;  // JUMP 1, always
      default: instr = 16'h0000;  // NOP
    endcase
  end

endmodule
