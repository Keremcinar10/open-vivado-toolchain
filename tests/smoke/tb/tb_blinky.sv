`default_nettype none
`timescale 1ns / 1ps
// Self-checking testbench: with WIDTH=4 the LED must toggle every 8 clock cycles.
// Define FORCE_FAIL to check that the framework reports failures (tests/smoke: sim.smoke_fail).
module tb_blinky;
  localparam int WIDTH = 4;
  logic clk = 1'b0;
  logic rst = 1'b1;
  wire  led;
  int   errors = 0;

  blinky #(.WIDTH(WIDTH)) dut (.clk(clk), .rst(rst), .led(led));

  always #5 clk = ~clk;  // 100 MHz

  initial begin
    repeat (2) @(posedge clk);
    rst <= 1'b0;
    // First edge after reset: count 0->1. LED (count[3]) is low for counts 1..7, high for 8..15.
    repeat (7) begin
      @(posedge clk);
      #1 if (led !== 1'b0) errors++;
    end
    repeat (8) begin
      @(posedge clk);
      #1 if (led !== 1'b1) errors++;
    end
`ifdef FORCE_FAIL
    errors++;
`endif
    if (errors == 0) begin
      $display("TEST PASSED");
    end else begin
      $display("TEST FAILED: %0d error(s)", errors);
    end
    $finish;
  end
endmodule
`default_nettype wire
