`default_nettype none
// cdc_blink - two clock domains, for the multi-clock flow test (XDC translation + timing report).
// Domain A (clk, 100 MHz board oscillator) runs a counter. Its MSB crosses into domain B (clk_b,
// an external clock on Pmod JB1) through a 2-flop synchronizer; every rising edge seen there
// toggles led[1]. led[0] is the MSB itself, so led[1] blinks at half the rate of led[0].
// rst (synchronous to clk) is also synchronized into domain B.
module cdc_blink #(
  parameter int WIDTH = 24
) (
  input  logic       clk,
  input  logic       clk_b,
  input  logic       rst,
  output logic [1:0] led
);
  // Domain A.
  logic [WIDTH-1:0] cnt_a;
  always_ff @(posedge clk) begin
    if (rst) cnt_a <= '0;
    else     cnt_a <= cnt_a + 1'b1;
  end

  // Domain B: reset synchronizer, MSB synchronizer (+1 flop for edge detection), toggle.
  logic [1:0] rst_sync;
  logic [2:0] msb_sync;
  logic       toggle_b;
  always_ff @(posedge clk_b) begin
    rst_sync <= {rst_sync[0], rst};
  end
  always_ff @(posedge clk_b) begin
    if (rst_sync[1]) begin
      msb_sync <= '0;
      toggle_b <= 1'b0;
    end else begin
      msb_sync <= {msb_sync[1:0], cnt_a[WIDTH-1]};
      if (msb_sync[1] && !msb_sync[2]) toggle_b <= !toggle_b;
    end
  end

  assign led = {toggle_b, cnt_a[WIDTH-1]};
endmodule
`default_nettype wire
