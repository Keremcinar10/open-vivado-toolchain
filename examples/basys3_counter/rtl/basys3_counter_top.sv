`default_nettype none
// Basys 3 example: a 16-bit counter shown on the LEDs and, in hex, on the 7-segment display.
//   btnC  reset             btnU  load the counter from sw[15:0]
//   btnD  count down (hold) btnL  pause (hold)          btnR  16x faster (hold)
// Counts CLK_DIV clk cycles per step (10 Hz at 100 MHz); simulations use small values.
module basys3_counter_top #(
    parameter int CLK_DIV     = 10_000_000,
    parameter int REFRESH_DIV = 100_000
) (
    input  logic        clk,
    input  logic [15:0] sw,
    input  logic        btnC,
    input  logic        btnU,
    input  logic        btnD,
    input  logic        btnL,
    input  logic        btnR,
    output logic [15:0] led,
    output logic [6:0]  seg,
    output logic        dp,
    output logic [3:0]  an
);
  localparam int FAST_DIV = (CLK_DIV >= 16) ? CLK_DIV / 16 : 1;

  logic        rst, load, down, pause, fast;
  logic [15:0] sw_s;
  logic        tick_slow, tick_fast;
  logic [15:0] count;

  sync2 #(.WIDTH(21)) u_sync (
      .clk(clk),
      .d  ({btnC, btnU, btnD, btnL, btnR, sw}),
      .q  ({rst, load, down, pause, fast, sw_s})
  );

  clk_divider #(.DIV(CLK_DIV))  u_slow (.clk(clk), .rst(rst), .tick(tick_slow));
  clk_divider #(.DIV(FAST_DIV)) u_fast (.clk(clk), .rst(rst), .tick(tick_fast));

  up_down_counter #(.WIDTH(16)) u_counter (
      .clk       (clk),
      .rst       (rst),
      .en        (!pause && (fast ? tick_fast : tick_slow)),
      .down      (down),
      .load      (load),
      .load_value(sw_s),
      .count     (count)
  );

  seg7_mux #(.REFRESH_DIV(REFRESH_DIV)) u_display (
      .clk  (clk),
      .rst  (rst),
      .value(count),
      .an_n (an),
      .seg_n(seg)
  );

  assign led = count;
  assign dp  = 1'b1;  // decimal points off (active low)
endmodule
`default_nettype wire
