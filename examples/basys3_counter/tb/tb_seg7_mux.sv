`default_nettype none
`timescale 1ns / 1ps
// seg7_mux (REFRESH_DIV=3): exactly one anode active, digits visited in order 0,1,2,3 with
// REFRESH_DIV cycles each, and segments always show the active digit's nibble.
module tb_seg7_mux;
  localparam int REFRESH_DIV = 3;
  localparam logic [15:0] VALUE = 16'h1A2F;

  logic       clk = 1'b0;
  logic       rst = 1'b1;
  wire  [3:0] an_n;
  wire  [6:0] seg_n;
  logic [3:0] nibble;
  wire  [6:0] seg_ref;
  int         errors = 0;
  int         digit, prev_digit, run;
  bit         first_run = 1'b1;

  seg7_mux #(.REFRESH_DIV(REFRESH_DIV)) dut (
      .clk(clk), .rst(rst), .value(VALUE), .an_n(an_n), .seg_n(seg_n)
  );
  hex_to_7seg u_ref (.hex(nibble), .seg_n(seg_ref));  // verified by tb_hex_to_7seg

  always #5 clk = ~clk;

  function automatic int active_digit(input logic [3:0] an);
    case (an)
      4'b1110: return 0;
      4'b1101: return 1;
      4'b1011: return 2;
      4'b0111: return 3;
      default: return -1;
    endcase
  endfunction

  initial begin
    repeat (2) @(posedge clk);
    rst <= 1'b0;
    @(posedge clk);
    #1;
    prev_digit = active_digit(an_n);
    if (prev_digit != 0) begin $display("ERROR: digit after reset = %0d", prev_digit); errors++; end
    run = 1;

    repeat (8 * 4 * REFRESH_DIV) begin
      @(posedge clk);
      #1;
      digit = active_digit(an_n);
      if (digit < 0) begin
        $display("ERROR: anodes %b are not one-hot", an_n);
        errors++;
      end else begin
        nibble = VALUE[digit*4 +: 4];
        #1;
        if (seg_n !== seg_ref) begin
          $display("ERROR: digit %0d shows %b, expected %b", digit, seg_n, seg_ref);
          errors++;
        end
        if (digit == prev_digit) begin
          run++;
        end else begin
          if (digit != (prev_digit + 1) % 4) begin
            $display("ERROR: digit %0d followed %0d", digit, prev_digit);
            errors++;
          end
          // The first run after reset may be shorter; later runs must be exactly REFRESH_DIV.
          if (run != REFRESH_DIV && !first_run) begin
            $display("ERROR: digit %0d active for %0d cycles", prev_digit, run);
            errors++;
          end
          run = 1;
          first_run = 1'b0;
        end
        prev_digit = digit;
      end
    end

    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED: %0d error(s)", errors);
    $finish;
  end
endmodule
`default_nettype wire
