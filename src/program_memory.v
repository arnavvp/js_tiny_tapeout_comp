/*
 * Copyright (c) 2024 Arnav Pandit
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Program memory: 32 lines of 16 bits. The loader writes it and the processor reads it.

module program_memory (
    input  wire        clk,
    input  wire        write,       // high for one cycle: store write_data now
    input  wire [4:0]  write_line,
    input  wire [15:0] write_data,
    input  wire [4:0]  line,        // which line the processor wants
    output wire [15:0] instr        // the instruction on that line
);

  reg [15:0] lines[0:31];

  always @(posedge clk) begin
    if (write) lines[write_line] <= write_data;
  end

  assign instr = lines[line];

endmodule
