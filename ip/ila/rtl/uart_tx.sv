`default_nettype none
// UART transmitter, 8N1, LSB first. Pulse `start` for one cycle while `busy` is low to send
// `data`; `busy` stays high until the stop bit is over. `tx` idles high.
// CLKS_PER_BIT = f_clk / baud (100 MHz / 115200 = 868), at least 2.
module uart_tx #(
    parameter int CLKS_PER_BIT = 868
) (
    input  logic       clk,
    input  logic       rst,
    input  logic       start,
    input  logic [7:0] data,
    output logic       busy,
    output logic       tx
);
  localparam int CW = $clog2(CLKS_PER_BIT);
  localparam logic [CW-1:0] FULL = CW'(CLKS_PER_BIT - 1);

  // frame = {stop, data[7:0]}, shifted out LSB first after the start bit
  logic [8:0]    frame;
  logic [3:0]    bits_left;
  logic [CW-1:0] cnt;

  assign busy = (bits_left != 4'd0);

  always_ff @(posedge clk) begin
    if (rst) begin
      frame     <= '1;
      bits_left <= '0;
      cnt       <= '0;
      tx        <= 1'b1;
    end else if (!busy) begin
      tx <= 1'b1;
      if (start) begin
        frame     <= {1'b1, data};
        bits_left <= 4'd10;
        cnt       <= '0;
        tx        <= 1'b0;  // start bit goes out on the next edge
      end
    end else if (cnt == FULL) begin
      cnt       <= '0;
      bits_left <= bits_left - 1'b1;
      frame     <= {1'b1, frame[8:1]};
      tx        <= (bits_left == 4'd1) ? 1'b1 : frame[0];
    end else begin
      cnt <= cnt + 1'b1;
    end
  end
endmodule
`default_nettype wire
