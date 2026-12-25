/*
 * Copyright (c) 2024 Arnav Pandit
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

// Loader: receives a program over three pins and stores it in the program memory.
// See "Loading a program" in docs/isa.md for the rules the sender must follow.

module loader (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        load_clk_pin,   // each rising edge means "read one bit"
    input  wire        load_data_pin,  // the bit
    input  wire        load_en_pin,    // high while a program is being sent
    output wire        write,          // high for one cycle: store write_data now
    output wire [4:0]  write_line,     // which line to store it in
    output wire [15:0] write_data,     // the instruction
    output wire        run             // high when the processor may run
);

  // Synchronizers: two flip-flops in a row for each pin, because the sender's
  // signals are not in step with our clock. Use only the second one.
  reg [1:0] load_clk_sync;
  reg [1:0] load_data_sync;
  reg [1:0] load_en_sync;
  wire load_clk  = load_clk_sync[1];
  wire load_data = load_data_sync[1];
  wire load_en   = load_en_sync[1];

  // Edge detectors: compare each signal with its value one cycle ago
  reg load_clk_before;
  reg load_en_before;
  wire clk_rose = load_clk && !load_clk_before;
  wire start    = load_en && !load_en_before;

  reg [8:0]  bit_count;  // top 5 bits: line number, bottom 4 bits: bit within the line
  reg [14:0] shift_in;   // the bits of this line received so far
  reg        complete;   // all 512 bits have arrived

  wire take_bit = load_en && !start && clk_rose && !complete;

  // The 16th bit completes an instruction, so store it straight away
  assign write      = take_bit && (bit_count[3:0] == 4'd15);
  assign write_line = bit_count[8:4];
  assign write_data = {shift_in, load_data};

  // The memory is random at power-up, so never run before a full program is in
  assign run = complete && !load_en;

  always @(posedge clk) begin
    if (!rst_n) begin
      load_clk_sync   <= 2'b00;
      load_data_sync  <= 2'b00;
      load_en_sync    <= 2'b00;
      load_clk_before <= 1'b0;
      load_en_before  <= 1'b0;
      bit_count       <= 9'd0;
      shift_in        <= 15'd0;
      complete        <= 1'b0;
    end else begin
      load_clk_sync   <= {load_clk_sync[0], load_clk_pin};
      load_data_sync  <= {load_data_sync[0], load_data_pin};
      load_en_sync    <= {load_en_sync[0], load_en_pin};
      load_clk_before <= load_clk; //order is not gonna matter of these statements because inside the always block
      load_en_before  <= load_en; //always gets older values

      if (start) begin
        bit_count <= 9'd0;
        complete  <= 1'b0;
      end else if (take_bit) begin
        shift_in  <= {shift_in[13:0], load_data};
        bit_count <= bit_count + 9'd1;
        if (bit_count == 9'd511) complete <= 1'b1;
      end
    end
  end

endmodule
