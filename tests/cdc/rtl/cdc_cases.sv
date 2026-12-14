`default_nettype none
// cdc_cases - one instance of every clock-domain-crossing class that cdc_check.tcl reports.
// Synthesis/P&R-only test design (instantiates PLLE2_BASE and BUFG: no simulation, no lint):
//   clk (100 MHz) -> PLL -> clk_50 / clk_150: related clocks, the crossing is timed against
//   the edge relation derived from the PLL parameters (REQ + RELATED);
//   clk -> clk_50: PLL input vs. output, related but phase unknown here (PLLIO);
//   clk -> clk_b (external, asynchronous): a 2-flop synchronizer with ASYNC_REG (SYNC), one
//   without it (SYNC + info; two 1-bit synchronizers -> MULTI), logic before the first stage
//   (LOGIC), a single flop used directly (UNSYNC), the same on the falling edge (UNSYNC,
//   FDRE_1) and a crossing into a clock enable (UNSYNC).
module cdc_cases (
  input  logic       clk,
  input  logic       clk_b,
  output logic [7:0] led
);
  logic fb, c50, c150, clk_50, clk_150;
  // VCO = 100 MHz * 12 = 1200 MHz; CLKOUT0 = 1200/24 = 50 MHz, CLKOUT1 = 1200/8 = 150 MHz.
  PLLE2_BASE #(
    .CLKIN1_PERIOD (10.0),
    .CLKFBOUT_MULT (12),
    .DIVCLK_DIVIDE (1),
    .CLKOUT0_DIVIDE(24),
    .CLKOUT1_DIVIDE(8)
  ) pll (
    .CLKIN1(clk), .CLKFBIN(fb), .CLKFBOUT(fb), .RST(1'b0), .PWRDWN(1'b0),
    .CLKOUT0(c50), .CLKOUT1(c150), .CLKOUT2(), .CLKOUT3(), .CLKOUT4(), .CLKOUT5(),
    .LOCKED()
  );
  BUFG bufg_50  (.I(c50),  .O(clk_50));
  BUFG bufg_150 (.I(c150), .O(clk_150));

  // Domain clk: free-running counter, the source of the crossings below.
  logic [23:0] cnt = '0;
  always_ff @(posedge clk) cnt <= cnt + 1'b1;

  // Related clocks: clk_50 -> clk_150.
  logic [7:0] a50 = '0;
  logic [7:0] q150 = '0;
  always_ff @(posedge clk_50)  a50  <= a50 + 8'd3;
  always_ff @(posedge clk_150) q150 <= q150 ^ a50;

  // PLL input -> PLL output.
  logic p50 = 1'b0;
  always_ff @(posedge clk_50) p50 <= cnt[7];

  // clk -> clk_b (asynchronous).
  (* ASYNC_REG = "TRUE" *) logic [1:0] s_good = '0;
  logic [1:0] s_two   = '0;
  logic [1:0] s_logic = '0;
  logic       r_bad   = 1'b0;
  logic       n_bad   = 1'b0;
  logic [3:0] r_ce    = '0;
  always_ff @(posedge clk_b) begin
    s_good  <= {s_good[0], cnt[20]};
    s_two   <= {s_two[0], cnt[21]};
    s_logic <= {s_logic[0], cnt[3] ^ cnt[4]};
    r_bad   <= cnt[5];
    if (cnt[6]) r_ce <= r_ce + 1'b1;
  end
  always_ff @(negedge clk_b) begin
    n_bad <= cnt[8];
  end

  assign led = {q150[7] ^ p50, r_ce[3], r_bad ^ s_two[1] ^ n_bad, s_logic[1], s_good[1], cnt[23],
                q150[0], a50[7]};
endmodule
`default_nettype wire
