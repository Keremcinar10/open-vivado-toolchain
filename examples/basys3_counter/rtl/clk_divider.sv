`default_nettype none
// Clock-enable generator: `tick` is high for one clk cycle every DIV cycles (DIV >= 1).
// Not a clock: logic stays in the single clk domain and uses `tick` as an enable.
module clk_divider #(
    parameter int DIV = 100_000_000
) (
    input  logic clk,
    input  logic rst,
    output logic tick
);
  localparam int W = (DIV > 1) ? $clog2(DIV) : 1;
  localparam logic [W-1:0] LAST = W'(DIV - 1);

  logic [W-1:0] count;

  always_ff @(posedge clk) begin
    if (rst) begin
      count <= '0;
      tick  <= 1'b0;
    end else if (count == LAST) begin
      count <= '0;
      tick  <= 1'b1;
    end else begin
      count <= count + 1'b1;
      tick  <= 1'b0;
    end
  end
endmodule
`default_nettype wire
