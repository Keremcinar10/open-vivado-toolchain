`default_nettype none
// UART receiver, 8N1, LSB first. `rx` may be asynchronous (2-flop synchronizer inside).
// `valid` is high for one clk cycle when `data` holds a new byte; a bad stop bit drops the byte.
// CLKS_PER_BIT = f_clk / baud (100 MHz / 115200 = 868), at least 4.
module uart_rx #(
    parameter int CLKS_PER_BIT = 868
) (
    input  logic       clk,
    input  logic       rst,
    input  logic       rx,
    output logic [7:0] data,
    output logic       valid
);
  localparam int CW = $clog2(CLKS_PER_BIT);
  localparam logic [CW-1:0] FULL = CW'(CLKS_PER_BIT - 1);
  localparam logic [CW-1:0] HALF = CW'(CLKS_PER_BIT / 2 - 1);

  typedef enum logic [1:0] {IDLE, START, DATA, STOP} state_t;

  (* ASYNC_REG = "TRUE" *) logic rx_meta;
  (* ASYNC_REG = "TRUE" *) logic rx_s;
  state_t        state;
  logic [CW-1:0] cnt;
  logic [2:0]    bit_idx;
  logic [7:0]    shift;

  always_ff @(posedge clk) begin
    rx_meta <= rx;
    rx_s    <= rx_meta;
  end

  always_ff @(posedge clk) begin
    valid <= 1'b0;
    if (rst) begin
      state   <= IDLE;
      cnt     <= '0;
      bit_idx <= '0;
      shift   <= '0;
      data    <= '0;
    end else begin
      case (state)
        IDLE: begin
          cnt <= '0;
          if (!rx_s) state <= START;
        end
        START: begin  // wait half a bit, then check that the line is still low
          if (cnt == HALF) begin
            cnt     <= '0;
            bit_idx <= '0;
            if (rx_s) state <= IDLE;
            else      state <= DATA;
          end else begin
            cnt <= cnt + 1'b1;
          end
        end
        DATA: begin  // sample in the middle of each data bit
          if (cnt == FULL) begin
            cnt     <= '0;
            shift   <= {rx_s, shift[7:1]};
            bit_idx <= bit_idx + 1'b1;
            if (bit_idx == 3'd7) state <= STOP;
          end else begin
            cnt <= cnt + 1'b1;
          end
        end
        STOP: begin
          if (cnt == FULL) begin
            cnt   <= '0;
            state <= IDLE;
            if (rx_s) begin
              data  <= shift;
              valid <= 1'b1;
            end
          end else begin
            cnt <= cnt + 1'b1;
          end
        end
        default: state <= IDLE;
      endcase
    end
  end

endmodule
`default_nettype wire
