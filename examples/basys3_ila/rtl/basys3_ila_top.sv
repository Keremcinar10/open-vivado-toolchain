`default_nettype none
// Basys 3 example: a 16-bit counter observed by the UART logic analyzer (ip/ila, 115200 8N1 on
// the USB-UART port). Probe (24 bits, LSB first): count[15:0], sw[2:0], {btnC,btnU,btnL,btnR,btnD}.
//   btnC  reset the counter     btnU  load the counter from sw[15:0]
//   btnD  count down (hold)     btnL  pause (hold)          btnR  probe only (trigger input)
//   sw[15] = 1: sample every clock; 0: sample once per counter step (every CLK_DIV clocks)
//   led[0] armed, led[1] triggered, led[2] done, led[15:3] = count[15:3]
// The analyzer has its own power-on reset, so btnC does not disturb a capture.
module basys3_ila_top #(
    parameter int CLK_DIV      = 100,   // counter steps at 1 MHz
    parameter int CLKS_PER_BIT = 868,   // 100 MHz / 115200 baud
    parameter int DEPTH        = 1024,
    parameter int PRETRIG      = 256
) (
    input  logic        clk,
    input  logic [15:0] sw,
    input  logic        btnC,
    input  logic        btnU,
    input  logic        btnD,
    input  logic        btnL,
    input  logic        btnR,
    input  logic        RsRx,
    output logic        RsTx,
    output logic [15:0] led
);
  logic [15:0] sw_s;
  logic        rst, load, down, pause, right;
  logic        tick;
  logic [15:0] count;
  logic        armed, triggered, done;

  sync2 #(.WIDTH(21)) u_sync (
      .clk(clk),
      .d({sw, btnC, btnU, btnD, btnL, btnR}),
      .q({sw_s, rst, load, down, pause, right})
  );

  clk_divider #(.DIV(CLK_DIV)) u_div (.clk(clk), .rst(rst), .tick(tick));

  up_down_counter #(.WIDTH(16)) u_count (
      .clk(clk), .rst(rst), .en(tick && !pause), .down(down),
      .load(load), .load_value(sw_s), .count(count)
  );

  // Power-on reset for the analyzer: held for 15 clocks after configuration. The initial value
  // is the FPGA configuration value of the register (Yosys keeps it as INIT).
  /* verilator lint_off PROCASSINIT */
  logic [3:0] por = '0;
  /* verilator lint_on PROCASSINIT */
  always_ff @(posedge clk) begin
    if (por != 4'hF) por <= por + 1'b1;
  end

  ila_core #(
      .WIDTH(24), .DEPTH(DEPTH), .PRETRIG(PRETRIG), .CLKS_PER_BIT(CLKS_PER_BIT)
  ) u_ila (
      .clk(clk),
      .rst(por != 4'hF),
      .probe({rst, load, pause, right, down, sw_s[2:0], count}),
      .sample_en(sw_s[15] || tick),
      .rx(RsRx),
      .tx(RsTx),
      .armed(armed),
      .triggered(triggered),
      .done(done)
  );

  assign led = {count[15:3], done, triggered, armed};
endmodule
`default_nettype wire
