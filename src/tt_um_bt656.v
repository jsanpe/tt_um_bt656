/*
 * Copyright (c) 2024 Your Name
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_example (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered, so you can ignore it
    input  wire       clk,      // clock
    input  wire       rst_n     // reset_n - low to reset
);

  reg [1:0] setup_bits;
  reg setup_flag;
  reg [7:0] r,g,b;
  reg [15:0] debug;
  reg hsync, vsync, data_valid;

  // List all unused inputs to prevent warnings
  wire _unused = &{ena, uio_in};
  
  assign uio_oe  = {8'b11111111};//,setup_flag?2'b11:2'b00,2'b11};

  reg [7:0] uo_q, uio_q;

  parameter 
    VGA6 = 2'd0,
    VGA12 = 2'd1,
    DVI12 = 2'd2,
    DVI24 = 2'd3;

  
  itu video_encoder(
      .data(ui_in), //data coming from adv7180
      .r(r), .g(g), .b(b), // rgb output from encoder 
      .hsync(hsync), .vsync(vsync), .data_valid(data_valid),
      .clk(clk),
      .rst_n(rst_n),
      .debug(debug)
  );

  always @(posedge clk) begin
    if (!rst_n) begin
      setup_bits <= 0;
      setup_flag <= 0;
    end else begin 
      if (!setup_flag) begin
        setup_bits <= 1; //uio_in[1:0]; //1;
        setup_flag <= 1'b1;
      end
      uo_out <= uo_q;
      uio_out <= uio_q;
    end 
  end

  always @(*) begin
    case (setup_bits)
      VGA6: begin
        uo_q = {hsync, b[6], g[6], r[6], vsync, b[7], g[7], r[7]} & (data_valid?8'hff:8'h88);
        uio_q = 0;
      end 
      VGA12: begin 
        uo_q  = {r[7:4], b[7:4]}&(data_valid?8'hff:8'h00);
        uio_q = {g[7:4], debug[11:10], vsync, hsync}&(data_valid?8'hff:8'h3);
      end 
      DVI12: begin
        uo_q = debug[7:0];
        uio_q = debug[15:8];
      end 
      DVI24: begin
        uo_q = debug[7:0];
        uio_q = debug[15:8];
      end
      default: begin
        uo_q = 0;
        uio_q = 0;
      end
    endcase
  end

endmodule
