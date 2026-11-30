`default_nettype none
`timescale 1ns / 1ps
// Top-level test with small dividers (CLK_DIV=4 -> FAST_DIV=1, REFRESH_DIV=2): counts up
// every CLK_DIV cycles, pause, count down, load from switches, fast mode, display sanity.
module tb_basys3_counter_top;
  localparam int CLK_DIV     = 4;
  localparam int REFRESH_DIV = 2;

  logic        clk = 1'b0;
  logic [15:0] sw = '0;
  logic        btnC = 1'b1;
  logic        btnU = 1'b0;
  logic        btnD = 1'b0;
  logic        btnL = 1'b0;
  logic        btnR = 1'b0;
  wire  [15:0] led;
  wire  [6:0]  seg;
  wire         dp;
  wire  [3:0]  an;
  int          errors = 0;
  bit          running = 1'b0;

  basys3_counter_top #(.CLK_DIV(CLK_DIV), .REFRESH_DIV(REFRESH_DIV)) dut (
      .clk(clk), .sw(sw), .btnC(btnC), .btnU(btnU), .btnD(btnD), .btnL(btnL), .btnR(btnR),
      .led(led), .seg(seg), .dp(dp), .an(an)
  );

  always #5 clk = ~clk;

  task automatic cycles(input int n);
    repeat (n) @(posedge clk);
    #1;
  endtask

  // Waits for the next LED change, then checks that the following change comes exactly
  // `period` cycles later and moves the count by `delta`.
  task automatic expect_step(input string what, input int delta, input int period);
    logic [15:0] start, want;
    int n;
    start = led;
    n = 0;
    while (led === start && n < 64) begin cycles(1); n++; end
    start = led;
    want  = start + delta[15:0];
    n = 0;
    while (led === start && n < 64) begin cycles(1); n++; end
    if (n != period || led !== want) begin
      $display("ERROR (%s): %h -> %h after %0d cycles, expected %h after %0d",
               what, start, led, n, want, period);
      errors++;
    end
  endtask

  // Display: one active-low anode at a time, decimal point off, and the rightmost digit
  // shows the low nibble of the count (catches top-level wiring errors).
  wire [6:0] seg_digit0;
  int        digit0_checks = 0;
  hex_to_7seg u_ref (.hex(led[3:0]), .seg_n(seg_digit0));  // verified by tb_hex_to_7seg

  always @(posedge clk) begin
    if (running) begin
      if (an == 4'b1110) begin
        digit0_checks++;
        if (seg !== seg_digit0) begin
          $display("ERROR: digit 0 shows %b for count %h, expected %b", seg, led, seg_digit0);
          errors++;
        end
      end
      if (!(an == 4'b1110 || an == 4'b1101 || an == 4'b1011 || an == 4'b0111)) begin
        $display("ERROR: anodes %b are not one-hot", an);
        errors++;
      end
      if (dp !== 1'b1) begin
        $display("ERROR: decimal point is on");
        errors++;
      end
    end
  end

  initial begin
    logic [15:0] held;

    cycles(4);
    btnC = 1'b0;  // release reset
    cycles(3);
    running = 1'b1;
    if (led !== 16'h0000) begin $display("ERROR: led = %h after reset", led); errors++; end

    expect_step("count up", 1, CLK_DIV);
    expect_step("count up", 1, CLK_DIV);

    btnL = 1'b1;  // pause
    cycles(4);
    held = led;
    cycles(5 * CLK_DIV);
    if (led !== held) begin $display("ERROR: count changed while paused"); errors++; end
    btnL = 1'b0;

    btnD = 1'b1;  // count down
    expect_step("count down", -1, CLK_DIV);
    btnD = 1'b0;

    sw   = 16'hBEEF;  // load from the switches
    btnU = 1'b1;
    cycles(4);
    if (led !== 16'hBEEF) begin $display("ERROR: led = %h after load", led); errors++; end
    btnU = 1'b0;
    expect_step("count after load", 1, CLK_DIV);

    btnR = 1'b1;  // fast mode: FAST_DIV = 1 -> one step per cycle
    cycles(3);
    expect_step("fast", 1, 1);
    btnR = 1'b0;

    btnC = 1'b1;  // reset again
    cycles(4);
    if (led !== 16'h0000) begin $display("ERROR: led = %h after second reset", led); errors++; end
    if (digit0_checks < 10) begin
      $display("ERROR: digit 0 checked only %0d times", digit0_checks);
      errors++;
    end

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED: %0d error(s)", errors);
    $finish;
  end
endmodule
`default_nettype wire
