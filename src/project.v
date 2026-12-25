/*
 * Copyright (c) 2024 Arnav Pandit
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Top level: connects the chip's pins to the loader, program memory and processor.

module tt_um_arnavvp_protocol_emulator (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  wire [4:0]  pc;     // cpu -> memory: which line do I need?
  wire [15:0] instr;  // memory -> cpu: the instruction on that line

  wire        write;       // loader -> memory: store an instruction
  wire [4:0]  write_line;
  wire [15:0] write_data;
  wire        run;         // loader -> cpu: a program is ready

  loader loader (
      .clk          (clk),
      .rst_n        (rst_n),
      .load_clk_pin (ui_in[0]),
      .load_data_pin(ui_in[1]),
      .load_en_pin  (ui_in[2]),
      .write        (write),
      .write_line   (write_line),
      .write_data   (write_data),
      .run          (run)
  );

  program_memory memory (
      .clk       (clk),
      .write     (write),
      .write_line(write_line),
      .write_data(write_data),
      .line      (pc),
      .instr     (instr)
  );

  cpu cpu (
      .clk   (clk),
      .rst_n (rst_n && run),  // held in reset until a program is loaded
      .instr (instr),
      .pc    (pc),
      .uo_out(uo_out)
  );

  // The uio pins are not used yet
  assign uio_out = 8'd0;
  assign uio_oe  = 8'd0;

  // List all unused inputs to prevent warnings
  wire _unused = &{ena, ui_in[7:3], uio_in, 1'b0};

endmodule
