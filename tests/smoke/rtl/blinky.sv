`default_nettype none
// Free-running counter; the MSB drives an LED. WIDTH is small in simulation, large on the board.
module blinky #(
    parameter int WIDTH = 27
) (
    input  logic clk,
    input  logic rst,
    output logic      led
);
  logic [WIDTH-1:0] count;

  always_ff @(posedge clk) begin
    if (rst) count <= '0;
    else     count <= count + 1'b1;
  end

  assign led = count[WIDTH-1];
endmodule
`default_nettype wire
