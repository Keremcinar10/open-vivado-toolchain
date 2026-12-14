`default_nettype none
`timescale 1ns / 1ps
// uart_tx -> uart_rx loopback: random bytes arrive in order, a frame takes 10 bit times,
// and a glitch shorter than half a bit on the line produces no byte.
module tb_uart;
  localparam int CPB = 8;  // clks per bit

  logic       clk = 1'b0;
  logic       rst = 1'b1;
  logic       start = 1'b0;
  logic [7:0] tx_data = '0;
  logic       glitch = 1'b0;
  wire        busy, tx_line, valid;
  wire  [7:0] rx_data;
  int         errors = 0;
  int         received = 0;
  logic [7:0] sent [64];
  realtime    t_rise = 0, t_fall = 0;

  always @(posedge busy) t_rise = $realtime;
  always @(negedge busy) t_fall = $realtime;

  uart_tx #(.CLKS_PER_BIT(CPB)) u_tx (
      .clk(clk), .rst(rst), .start(start), .data(tx_data), .busy(busy), .tx(tx_line)
  );
  uart_rx #(.CLKS_PER_BIT(CPB)) u_rx (
      .clk(clk), .rst(rst), .rx(tx_line && !glitch), .data(rx_data), .valid(valid)
  );

  always #5 clk = ~clk;

  always @(posedge clk) begin
    if (valid) begin
      if (received >= 64) begin
        $display("ERROR: unexpected byte %h", rx_data);
        errors++;
      end else if (rx_data !== sent[received]) begin
        $display("ERROR: byte %0d = %h, expected %h", received, rx_data, sent[received]);
        errors++;
      end
      received++;
    end
  end

  task automatic send(input logic [7:0] b, input int idx);
    while (busy) @(posedge clk);
    sent[idx] = b;
    tx_data <= b;
    start   <= 1'b1;
    @(posedge clk);
    start <= 1'b0;
    @(posedge clk);
  endtask

  initial begin
    repeat (3) @(posedge clk);
    rst <= 1'b0;
    repeat (3) @(posedge clk);

    // Frame length: busy for exactly 10 bit times (10 ns clock period).
    send(8'hA5, 0);
    @(negedge busy);
    #1;
    if (t_fall - t_rise != 10 * CPB * 10) begin
      $display("ERROR: frame took %0t ns, expected %0d clks", t_fall - t_rise, 10 * CPB);
      errors++;
    end

    for (int i = 1; i < 64; i++) send(8'($urandom), i);
    while (busy) @(posedge clk);
    repeat (2 * CPB) @(posedge clk);
    if (received != 64) begin
      $display("ERROR: received %0d bytes, expected 64", received);
      errors++;
    end

    // A glitch of CPB/2 - 2 clks must not start a byte.
    glitch <= 1'b1;
    repeat (CPB / 2 - 2) @(posedge clk);
    glitch <= 1'b0;
    repeat (12 * CPB) @(posedge clk);
    if (received != 64) begin
      $display("ERROR: glitch produced a byte");
      errors++;
    end

    if (errors == 0) $display("TEST PASSED");
    else $display("TEST FAILED: %0d errors", errors);
    $finish;
  end
endmodule
`default_nettype wire
