`default_nettype none
// 4-digit multiplexed 7-segment driver (active-low anodes and segments, as on Basys 3).
// Shows `value` in hex; digit 0 (an_n[0], rightmost) is value[3:0]. The active digit
// advances every REFRESH_DIV clk cycles (100_000 at 100 MHz = 1 kHz, 250 Hz per digit).
module seg7_mux #(
    parameter int REFRESH_DIV = 100_000
) (
    input  logic        clk,
    input  logic        rst,
    input  logic [15:0] value,
    output logic [3:0]  an_n,
    output logic [6:0]  seg_n
);
  logic       tick;
  logic [1:0] digit;
  logic [3:0] nibble;

  clk_divider #(.DIV(REFRESH_DIV)) u_refresh (.clk(clk), .rst(rst), .tick(tick));

  always_ff @(posedge clk) begin
    if (rst)       digit <= 2'd0;
    else if (tick) digit <= digit + 2'd1;
  end

  always_comb begin
    case (digit)
      2'd0:    nibble = value[3:0];
      2'd1:    nibble = value[7:4];
      2'd2:    nibble = value[11:8];
      default: nibble = value[15:12];
    endcase
  end

  assign an_n = ~(4'b0001 << digit);

  hex_to_7seg u_decode (.hex(nibble), .seg_n(seg_n));
endmodule
`default_nettype wire
