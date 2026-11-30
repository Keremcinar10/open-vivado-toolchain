`default_nettype none
`timescale 1ns / 1ps
// up_down_counter (WIDTH=4): directed wrap-around checks, then random stimulus compared
// against a reference model.
module tb_up_down_counter;
  localparam int WIDTH = 4;

  logic             clk = 1'b0;
  logic             rst = 1'b1;
  logic             en = 1'b0;
  logic             down = 1'b0;
  logic             load = 1'b0;
  logic [WIDTH-1:0] load_value = '0;
  wire  [WIDTH-1:0] count;
  logic [WIDTH-1:0] model = '0;
  int               errors = 0;

  up_down_counter #(.WIDTH(WIDTH)) dut (
      .clk(clk), .rst(rst), .en(en), .down(down),
      .load(load), .load_value(load_value), .count(count)
  );

  always #5 clk = ~clk;

  // Reference model, updated on the same edge as the DUT.
  always @(posedge clk) begin
    if (rst)       model <= '0;
    else if (load) model <= load_value;
    else if (en)   model <= down ? model - 1'b1 : model + 1'b1;
  end

  task automatic step_and_check(input string what);
    @(posedge clk);
    #1;
    if (count !== model) begin
      $display("ERROR (%s): count = %h, expected %h", what, count, model);
      errors++;
    end
  endtask

  initial begin
    step_and_check("reset");
    rst = 1'b0;

    // Up from F wraps to 0.
    load = 1'b1; load_value = 4'hF; step_and_check("load F");
    load = 1'b0; en = 1'b1;          step_and_check("wrap up");
    if (count !== 4'h0) begin $display("ERROR: no wrap to 0"); errors++; end

    // Down from 0 wraps to F.
    down = 1'b1; step_and_check("wrap down");
    if (count !== 4'hF) begin $display("ERROR: no wrap to F"); errors++; end

    // Hold when disabled.
    en = 1'b0; repeat (3) step_and_check("hold");
    if (count !== 4'hF) begin $display("ERROR: count changed while disabled"); errors++; end

    // Random stimulus, including occasional resets.
    repeat (300) begin
      rst        = ($urandom % 20) == 0;
      load       = ($urandom % 8) == 0;
      en         = ($urandom % 4) != 0;
      down       = 1'($urandom);
      load_value = WIDTH'($urandom);
      step_and_check("random");
    end

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED: %0d error(s)", errors);
    $finish;
  end
endmodule
`default_nettype wire
