`default_nettype none

module itu (
    input  wire [7:0] data,  // Dedicated inputs
    output reg  [7:0] r,
    output reg  [7:0] g,
    output reg  [7:0] b,
    output reg  hsync,
    output reg  vsync,
    output reg  data_valid,  
    input  wire clk,         // clock
    input  wire rst_n,        // reset_n - low to reset
    output reg [15:0] debug
);

`include "csc_v2.vh"

// State machine
parameter IDLE = 0, // reset 
          S1 = 1,   // FF
          S2 = 2,   // 00
          S3 = 3,   // 00 
          SAV = 4,  // XY
          EAV = 5,  // XY
          AVID = 6,
          PVID = 7;

reg [2:0] state , next_state;

reg [7:0] data_q;

reg field, vert_blank; 
reg last_field, last_vert_blank;
reg next_f, next_v;

reg [7:0] Cr, Y, Cb;
reg [7:0] r_q, g_q, b_q; //hace falta?

reg next_output_rgb_valid;

reg [10:0] line_count, pix_counter, last_line_count;

wire is_ntsc_sensor, progressive, is_ntsc;

reg [1:0] interlaced_flags;
reg interlaced_decision;
wire [1:0] current_interlaced_flags = (interlaced_flags << 1) | ((last_field!=field)?2'b1:2'b0);

reg [2:0] ntsc_flags;
reg ntsc_decision;
wire [2:0] current_ntsc_flags = (ntsc_flags<<1)|{2'b00, is_ntsc_sensor};

wire frame_boundary;
assign frame_boundary = (last_vert_blank == 0 && vert_blank == 1);
assign is_ntsc_sensor = pix_counter >= 1714 && pix_counter <= 1718;
assign progressive = !interlaced_decision;
assign is_ntsc = ntsc_decision;

reg [3:0] frame_sequence;

always @(posedge clk) // or negedge rst_n)
begin
  if(!rst_n) begin
    state <= IDLE;
    data_q <= 0;
    //data_valid <= 0;
  end else begin
    // state update on every tick 
    debug <= {frame_sequence[3:0], is_ntsc, interlaced_decision, last_line_count[9:0]};
    state <= next_state;
    data_q <= data;

    if (state == IDLE) begin
      vert_blank <= 0;
      data_valid <= 0;
      pix_counter <= 0;
      line_count <= 11'b0;
      interlaced_flags <= 2'b0;
      interlaced_decision <= 0;
      ntsc_flags <= 3'b00;
      ntsc_decision <= 0;
      last_field <= 0;
      last_vert_blank <= 0;
      frame_sequence <= 0;
    end else begin
      pix_counter <= pix_counter + 1;
      data_valid <= next_output_rgb_valid;
      field <= next_f;
      vert_blank <= next_v;

      if (state == EAV) begin
        //EAV signals the start of a new line
        last_vert_blank <= vert_blank; //capture V flag on EAV to detect transitions
        line_count <= line_count + 1; //increment the number of lines in the current frame

        //format detection: NTSC should have 1716 pixels (we leave some slack pixel count)
        //For reference: PAL should have 1728
        ntsc_flags <= current_ntsc_flags;
        if(current_ntsc_flags == 3'b000) ntsc_decision <= 0;
        else if(current_ntsc_flags == 3'b111) ntsc_decision <= 1;
        pix_counter <= 1;

        //Updates needed when a frame change is detected
        if (frame_boundary) begin
          //a new frame is starting
          last_field <= field; //capture F indicator
          interlaced_flags <= current_interlaced_flags;
          //if(current_interlaced_flags==2'b00) interlaced_decision <= 0;
          //else if(current_interlaced_flags==2'b11) interlaced_decision <= 1;
          if (last_line_count[0] != line_count[0]) interlaced_decision <= 1;
          else interlaced_decision <= 0;
          last_line_count <= line_count;
          frame_sequence <= frame_sequence + 1;
          line_count <= 1;
        end
      end 
    end
  end 
end


// Update state machine (next state, field, vert_blank)
always @(*)
begin
  next_f = data_q[6];
  next_v = data_q[5];
  case(state)
    IDLE: begin
      if (data_q == 8'hff) next_state = S1;
      else next_state = IDLE;
    end

    S1: begin //FF received, waiting 00
      if (data_q == 8'h0) next_state = S2;
      else next_state = (data_q==8'hff)?S1:IDLE;
    end

    S2: begin //FF00 received, waiting 00
      if (data_q == 8'h0) next_state = S3;
      else next_state = (data_q==8'hff)?S1:IDLE;
    end

    S3: begin //FF0000 received, next data is XY
      next_state = (data_q==8'hff)?S1:IDLE;
      if (data_q[7] == 1'b1 && 
          data_q[3] == (data_q[5]^data_q[4]) &&
          data_q[2] == (data_q[6]^data_q[4]) &&
          data_q[1] == (data_q[6]^data_q[5]) &&
          data_q[0] == (data_q[6]^data_q[5]^data_q[4])
        ) begin 
        next_state = data_q[4]==0?SAV:EAV;
      end
    end

    EAV, SAV: begin 
      if (data_q == 8'hff) next_state = S1;
      else next_state = state==SAV?AVID:PVID;
    end

    default: begin
      if (data_q == 8'hff) next_state = S1;
      else next_state = state;
    end
  endcase
end

//Color space conversion
always @(posedge clk)
begin
  if(state==SAV) begin
    Cb <= data_q;
    Y <= 0;
    Cr <= 0;
  end 
  else if (state==AVID && last_vert_blank==0 && data_q != 8'hff) begin
    if (Y==0) begin
      Y <= data_q;
    end
    else begin //TODO: convert to registered version
      {r_q, g_q, b_q} = to_rgb(Y, Cb==0?data_q:Cb, Cr==0?data_q:Cr);
      r <= r_q;
      g <= g_q;
      b <= b_q;
      next_output_rgb_valid <= 1;
      Y <= 0;
      Cr <= Cr==0?data_q:0;
      Cb <= Cb==0?data_q:0;
    end 
  end else next_output_rgb_valid <= 0;
end


always @(*)
begin
  // generate hsync, front porch size depends on the standard
  hsync = is_ntsc && (pix_counter>=29 && pix_counter<=156);
  hsync = hsync || (is_ntsc == 0 && pix_counter>=25 && pix_counter<=152);

  // vsync has 4 cases, ntsc / pal * progressive / interlaced
  // ntsc / pal comes from the is_ntsc flag
  // progressive when oddlinesequence in [00, 11] (last two frame were both
  // either odd or even in number of lines)
  // ntsc + progressive => 240p : voffset = 3L, hoffset = 0, vsize = 3L
  // ntsc + interlaced => 480i : frame 1(f==1) 3L,0,3L ; frame 2 2L, L/2, 3L
  // pal + progressive => 288p: 2L 0 2.5L
  // pal +interlaced => 576i: frame 1 2 0 2.5L, frame 2 2L L/2 2.5L 
  if (is_ntsc) begin
    if (last_line_count[0] == 1'b0) begin
      vsync = line_count > 3 && line_count <= 6;
    end else begin
      vsync = line_count > 3 && line_count <=5;
      vsync = vsync || (line_count == 3 && pix_counter >= 858);
      vsync = vsync || (line_count == 6 && pix_counter <= 857);
    end
  end else begin
    if (progressive) begin
      vsync = line_count > 2 && line_count <=4;
      vsync = vsync || (line_count == 5 && pix_counter <= 864);
    end else begin
      if (last_field == 1) begin
        vsync = line_count >= 3 && line_count <= 4;
        vsync = vsync || (line_count == 5 && pix_counter <= 864);
      end else begin
        vsync = line_count > 3 && line_count <= 5;
        vsync = vsync || (line_count == 3 && pix_counter >= 865);
      end
    end
  end
end

endmodule
