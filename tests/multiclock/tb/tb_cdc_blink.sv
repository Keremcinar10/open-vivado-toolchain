`default_nettype none
`timescale 1ns / 1ps
// Self-checking testbench for cdc_blink: clk (10 ns) and clk_b (7.3 ns, unrelated) run freely.
// Every rising edge of led[0] (domain A MSB) must toggle led[1] (domain B) exactly once.
module tb_cdc_blink;
  localparam int WIDTH = 4;      // MSB period = 16 clk cycles
  localparam int EDGES = 12;     // MSB rising edges to check
  logic clk   = 1'b0;
  logic clk_b = 1'b0;
  logic rst   = 1'b1;
  wire  [1:0] led;
  int   a_edges = 0;
  int   b_toggles = 0;
  logic led1_q = 1'b0;

  cdc_blink #(.WIDTH(WIDTH)) dut (.clk(clk), .clk_b(clk_b), .rst(rst), .led(led));

  always #5    clk   = ~clk;
  always #3.65 clk_b = ~clk_b;

  always @(posedge led[0]) if (!rst) a_edges++;
  always @(posedge clk_b) begin
    if (!rst && led[1] !== led1_q) b_toggles++;
    led1_q <= led[1];
  end

  initial begin
    repeat (4) @(posedge clk);       // long enough for the clk_b reset synchronizer
    rst <= 1'b0;
    wait (a_edges == EDGES);
    repeat (8) @(posedge clk_b);     // synchronizer + edge-detect latency
    if (b_toggles == EDGES && led[1] == 1'b0) begin
      $display("TEST PASSED");
    end else begin
      $display("TEST FAILED: %0d MSB edges in domain A, %0d toggles in domain B", a_edges,
               b_toggles);
    end
    $finish;
  end
endmodule
`default_nettype wire
