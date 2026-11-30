`default_nettype none
// Loadable up/down counter. Priority: rst > load > en (count up, or down when `down`).
// Wraps around at both ends.
module up_down_counter #(
    parameter int WIDTH = 16
) (
    input  logic             clk,
    input  logic             rst,
    input  logic             en,
    input  logic             down,
    input  logic             load,
    input  logic [WIDTH-1:0] load_value,
    output logic [WIDTH-1:0] count
);
  always_ff @(posedge clk) begin
    if (rst)       count <= '0;
    else if (load) count <= load_value;
    else if (en)   count <= down ? count - 1'b1 : count + 1'b1;
  end
endmodule
`default_nettype wire
