/*
 * Copyright (c) 2024 Arnav Pandit
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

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

reg [4:0]  pc;          // which line we are on
reg [11:0] wait_count;  // cycles spent in this WAIT
reg [7:0]  uo_reg;      // value of the uo pins

reg [15:0] instr;
always @(*) begin
  case (pc)
    5'd0:    instr = 16'h10C0;  // SET uo0, toggle
    5'd1:    instr = 16'h2004;  // WAIT 4
    5'd2:    instr = 16'h3000;  // JUMP 0, always
    default: instr = 16'h0000;  // NOP
  endcase
end

wire [3:0]  opcode      = instr[15:12];
wire [3:0]  set_pin     = instr[11:8];
wire [1:0]  set_action  = instr[7:6];
wire [11:0] wait_cycles = instr[11:0];
wire [4:0]  jump_line   = instr[11:7];
wire [2:0]  jump_when   = instr[6:4];

always @(posedge clk) begin
  if (!rst_n) begin
    pc         <= 5'd0;
    wait_count <= 12'd0;
    uo_reg     <= 8'd0;
  end else begin
    pc <= pc + 5'd1;                  // normally go to the next line

    case (opcode)
      4'd1: begin                     // SET
        if (set_pin < 4'd8) begin     // only uo pins for now
          case (set_action)
            2'b00:   uo_reg[set_pin[2:0]] <= 1'b0;
            2'b01:   uo_reg[set_pin[2:0]] <= 1'b1;
            2'b11:   uo_reg[set_pin[2:0]] <= ~uo_reg[set_pin[2:0]];
            default: ;                // release: does nothing on uo
          endcase
        end
      end

      4'd2: begin                     // WAIT
        if (wait_count + 12'd1 < wait_cycles) begin
          wait_count <= wait_count + 12'd1;
          pc         <= pc;           // stay on this line
        end else begin
          wait_count <= 12'd0;        // finished
        end
      end

      4'd3: begin                     // JUMP
        if (jump_when == 3'b000) pc <= jump_line;
      end

      default: ;                      // NOP
    endcase
  end
end

assign uo_out  = uo_reg;
assign uio_out = 8'd0;
assign uio_oe  = 8'd0;
wire _unused = &{ena, ui_in, uio_in, 1'b0};

endmodule
