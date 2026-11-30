`default_nettype none
`timescale 1ns / 1ps
// Exhaustive check of hex_to_7seg against an independent per-segment description:
// LIT[s*16 + d] is 1 when segment s (0 = a ... 6 = g) is lit for hex digit d.
module tb_hex_to_7seg;
  // One flat vector (Icarus cannot index constant arrays with two variables); a = LSBs.
  localparam logic [111:0] LIT = {
      16'hEF7C,  // g
      16'hDF71,  // f
      16'hFD45,  // e
      16'h7B6D,  // d
      16'h2FFB,  // c
      16'h279F,  // b
      16'hD7ED   // a
  };

  logic [3:0] hex;
  wire  [6:0] seg_n;
  int         errors = 0;
  logic       want;

  hex_to_7seg dut (.hex(hex), .seg_n(seg_n));

  initial begin
    for (int d = 0; d < 16; d++) begin
      hex = d[3:0];
      #1;
      for (int s = 0; s < 7; s++) begin
        want = ~LIT[s*16 + d];
        if (seg_n[s] !== want) begin
          $display("ERROR: digit %h segment %0d = %b, expected %b", d, s, seg_n[s], want);
          errors++;
        end
      end
    end
    if (errors == 0) $display("TEST PASSED");
    else             $display("TEST FAILED: %0d error(s)", errors);
    $finish;
  end
endmodule
`default_nettype wire
