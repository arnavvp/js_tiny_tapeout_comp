/*
 * Copyright (c) 2024 Arnav Pandit
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// The processor: runs one instruction at a time. See docs/isa.md for the instruction set.

module cpu (
    input  wire        clk,
    input  wire        rst_n,
    input  wire [15:0] instr,  // the instruction on the current line
    output reg  [4:0]  pc,     // which line we are on
    output reg  [7:0]  uo_out  // value of the uo pins
);

  // Which instruction is it?
  localparam OP_SET       = 4'd1;
  localparam OP_WAIT      = 4'd2;
  localparam OP_JUMP      = 4'd3;
  localparam OP_LOAD      = 4'd4;
  localparam OP_COUNT     = 4'd7;
  localparam OP_SHIFT_OUT = 4'd8;

  // SET: what to do with the pin
  localparam PIN_LOW     = 2'b00;
  localparam PIN_HIGH    = 2'b01;
  localparam PIN_TOGGLE  = 2'b11;

  // JUMP: when to jump
  localparam WHEN_ALWAYS   = 3'b000;
  localparam WHEN_NOT_ZERO = 3'b001;
  localparam WHEN_ZERO     = 3'b010;

  // What the processor remembers (as well as pc and uo_out)
  reg [11:0] wait_count;  // cycles spent in this WAIT
  reg [7:0]  loop_count;  // repeats left, set by COUNT
  reg [7:0]  shift_out;   // byte being sent

  // Decoder: cut the instruction into its fields
  wire [3:0]  opcode      = instr[15:12];
  wire [3:0]  pin         = instr[11:8];  // SET and SHIFT OUT
  wire [1:0]  set_action  = instr[7:6];
  wire [11:0] wait_cycles = instr[11:0];
  wire [4:0]  jump_line   = instr[11:7];
  wire [2:0]  jump_when   = instr[6:4];
  wire [7:0]  number      = instr[7:0];   // LOAD and COUNT
  wire        high_first  = instr[7];     // SHIFT OUT

  wire is_uo_pin = (pin < 4'd8);          // pins 8-15 (uio) are not built yet

  always @(posedge clk) begin
    if (!rst_n) begin
      pc         <= 5'd0;
      uo_out     <= 8'd0;
      wait_count <= 12'd0;
      loop_count <= 8'd0;
      shift_out  <= 8'd0;
    end else begin
      pc <= pc + 5'd1;  // normally go to the next line

      case (opcode)
        OP_SET: begin
          if (is_uo_pin) begin
            case (set_action)
              PIN_LOW:    uo_out[pin[2:0]] <= 1'b0;
              PIN_HIGH:   uo_out[pin[2:0]] <= 1'b1;
              PIN_TOGGLE: uo_out[pin[2:0]] <= ~uo_out[pin[2:0]];
              default: ;  // release: does nothing on uo pins
            endcase
          end
        end

        OP_WAIT: begin
          if (wait_count + 12'd1 < wait_cycles) begin
            wait_count <= wait_count + 12'd1;
            pc         <= pc;     // stay on this line
          end else begin
            wait_count <= 12'd0;  // finished
          end
        end

        OP_JUMP: begin
          case (jump_when)
            WHEN_ALWAYS: pc <= jump_line;
            WHEN_NOT_ZERO: begin
              loop_count <= loop_count - 8'd1;
              if (loop_count != 8'd1) pc <= jump_line;  // sees the value before subtracting
            end
            WHEN_ZERO: if (loop_count == 8'd0) pc <= jump_line;
            default: ;  // pin jumps come later
          endcase
        end

        OP_LOAD: shift_out <= number;

        OP_COUNT: loop_count <= number;

        OP_SHIFT_OUT: begin
          if (high_first) begin
            if (is_uo_pin) uo_out[pin[2:0]] <= shift_out[7];
            shift_out <= {shift_out[6:0], 1'b0};  // move everything up
          end else begin
            if (is_uo_pin) uo_out[pin[2:0]] <= shift_out[0];
            shift_out <= {1'b0, shift_out[7:1]};  // move everything down
          end
        end

        default: ;  // NOP and unknown opcodes do nothing
      endcase
    end
  end

endmodule
