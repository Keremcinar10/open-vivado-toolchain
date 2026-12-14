`default_nettype none
// Integrated logic analyzer with a UART host interface (8N1, CLKS_PER_BIT = f_clk / baud).
//
// Captures `probe` on every clk cycle where `sample_en` is high into a DEPTH-entry buffer
// (inferred block RAM). After arming, PRETRIG samples are recorded first, then the trigger is
// looked for; the trigger sample is followed by DEPTH-PRETRIG-1 more samples, so the dump holds
// PRETRIG samples before the trigger, the trigger sample at index PRETRIG, and the rest after it.
//
// Trigger (checked on each sample): ((probe ^ VALUE) & MASK) == 0, and every bit set in EDGE has
// a rising edge (0 in the previous sample, 1 now). MASK = EDGE = 0 (reset) triggers at once.
//
// Host commands (one byte; N = ceil(WIDTH/8) bytes follow, least significant byte first):
//   'V' + N bytes  trigger VALUE         'A'  arm (restart a capture; ignored while dumping)
//   'M' + N bytes  trigger MASK          'T'  force the trigger (next sample, once armed)
//   'E' + N bytes  rising-EDGE mask      'S'  reply 1 status byte {5'b0, done, triggered, armed}
//   'D'  dump: if done, reply "ILA1", WIDTH, log2(DEPTH), PRETRIG (2 bytes LE), then DEPTH
//        samples oldest first, N bytes each, LSB first; if not done, reply '!'.
// Other bytes are ignored. 'A', 'S', 'D' sent during a reply are served after it ('A' first).
// A V/M/E payload with no byte for 16 bit times is dropped (the parser waits for a command).
// See cmake/scripts/ila_to_vcd.cmake for turning a dump into a waveform.
module ila_core #(
    parameter int WIDTH        = 32,    // 1..255
    parameter int DEPTH        = 1024,  // power of two, 4..65536
    parameter int PRETRIG      = DEPTH / 4,  // 0..DEPTH-1
    parameter int CLKS_PER_BIT = 868
) (
    input  logic             clk,
    input  logic             rst,
    input  logic [WIDTH-1:0] probe,
    input  logic             sample_en,
    input  logic             rx,
    output logic             tx,
    output logic             armed,
    output logic             triggered,
    output logic             done
);
  localparam int NB = (WIDTH + 7) / 8;
  localparam int PW = NB * 8;
  localparam int AW = $clog2(DEPTH);
  localparam int POST_LEFT = DEPTH - PRETRIG - 1;  // samples after the trigger sample
  localparam int HDR_BYTES = 8;

  // ---------------------------------------------------------------- UART
  logic [7:0] rx_data;
  logic       rx_valid;
  logic       tx_start;
  logic [7:0] tx_data;
  logic       tx_busy;

  uart_rx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_rx (
      .clk(clk), .rst(rst), .rx(rx), .data(rx_data), .valid(rx_valid)
  );
  uart_tx #(.CLKS_PER_BIT(CLKS_PER_BIT)) u_tx (
      .clk(clk), .rst(rst), .start(tx_start), .data(tx_data), .busy(tx_busy), .tx(tx)
  );

  // ---------------------------------------------------------------- command parser
  logic [PW-1:0] trig_value, trig_mask, trig_edge;
  logic [1:0]    load_sel;   // 0 = value, 1 = mask, 2 = edge
  logic [7:0]    load_left;  // payload bytes still expected (0 = waiting for a command)
  logic          arm_req, force_req, status_req, dump_req;
  // A payload cut short (host restarted, noise) is dropped after IDLE_CLKS without a byte, so
  // the parser cannot stay stuck swallowing later commands as payload.
  localparam int IDLE_CLKS = 16 * CLKS_PER_BIT;
  localparam int IW = $clog2(IDLE_CLKS + 1);
  logic [IW-1:0] idle_cnt;

  always_ff @(posedge clk) begin
    arm_req    <= 1'b0;
    force_req  <= 1'b0;
    status_req <= 1'b0;
    dump_req   <= 1'b0;
    if (rst) begin
      trig_value <= '0;
      trig_mask  <= '0;
      trig_edge  <= '0;
      load_sel   <= '0;
      load_left  <= '0;
      idle_cnt   <= '0;
    end else if (!rx_valid) begin
      if (load_left == 8'd0 || idle_cnt == IW'(IDLE_CLKS)) begin
        load_left <= '0;
        idle_cnt  <= '0;
      end else begin
        idle_cnt <= idle_cnt + 1'b1;
      end
    end else begin
      idle_cnt <= '0;
      if (load_left != 8'd0) begin
        // shift in from the top: after N bytes the first byte is the least significant one
        case (load_sel)
          2'd0:    trig_value <= shift_in(trig_value, rx_data);
          2'd1:    trig_mask  <= shift_in(trig_mask, rx_data);
          default: trig_edge  <= shift_in(trig_edge, rx_data);
        endcase
        load_left <= load_left - 1'b1;
      end else begin
        case (rx_data)
          "V": begin load_sel <= 2'd0; load_left <= 8'(NB); end
          "M": begin load_sel <= 2'd1; load_left <= 8'(NB); end
          "E": begin load_sel <= 2'd2; load_left <= 8'(NB); end
          "A": arm_req    <= 1'b1;
          "T": force_req  <= 1'b1;
          "S": status_req <= 1'b1;
          "D": dump_req   <= 1'b1;
          default: ;
        endcase
      end
    end
  end

  function automatic logic [PW-1:0] shift_in(input logic [PW-1:0] cur, input logic [7:0] b);
    shift_in = PW'({b, cur} >> 8);
  endfunction

  // ---------------------------------------------------------------- capture
  typedef enum logic [2:0] {C_IDLE, C_PRE, C_WAIT, C_POST, C_DONE} cstate_t;

  cstate_t       cstate;
  logic [AW-1:0] wr_ptr;
  logic [AW:0]   pre_cnt;
  logic [AW:0]   post_left;
  logic          force_pend;
  logic          arm_pend;  // 'A' that arrived while a reply was going out
  logic [PW-1:0] cur, prev;
  localparam int PRE_LAST = (PRETRIG > 0) ? PRETRIG - 1 : 0;
  logic          hit;
  logic          dumping;

  assign cur = PW'(probe);
  assign hit = force_pend
             || ((((cur ^ trig_value) & trig_mask) == '0) && ((trig_edge & ~(~prev & cur)) == '0));

  logic          we;
  assign we = sample_en && (cstate == C_PRE || cstate == C_WAIT || cstate == C_POST);

  always_ff @(posedge clk) begin
    if (rst) begin
      cstate     <= C_IDLE;
      wr_ptr     <= '0;
      pre_cnt    <= '0;
      post_left  <= '0;
      force_pend <= 1'b0;
      arm_pend   <= 1'b0;
      prev       <= '0;
      triggered  <= 1'b0;
    end else begin
      if (sample_en) prev <= cur;
      if (force_req && cstate != C_IDLE && cstate != C_DONE) force_pend <= 1'b1;
      if (arm_req) arm_pend <= 1'b1;

      if ((arm_req || arm_pend) && !dumping) begin
        cstate     <= (PRETRIG == 0) ? C_WAIT : C_PRE;
        wr_ptr     <= '0;
        pre_cnt    <= '0;
        force_pend <= 1'b0;
        arm_pend   <= 1'b0;
        triggered  <= 1'b0;
      end else if (we) begin
        wr_ptr <= wr_ptr + 1'b1;
        case (cstate)
          C_PRE: begin
            pre_cnt <= pre_cnt + 1'b1;
            if (pre_cnt == (AW + 1)'(PRE_LAST)) cstate <= C_WAIT;
          end
          C_WAIT: begin
            if (hit) begin
              triggered  <= 1'b1;
              force_pend <= 1'b0;
              post_left  <= (AW + 1)'(POST_LEFT);
              if (POST_LEFT == 0) cstate <= C_DONE;
              else                cstate <= C_POST;
            end
          end
          default: begin  // C_POST
            post_left <= post_left - 1'b1;
            if (post_left == (AW + 1)'(1)) cstate <= C_DONE;
          end
        endcase
      end
    end
  end

  assign armed = (cstate == C_PRE) || (cstate == C_WAIT) || (cstate == C_POST);
  assign done  = (cstate == C_DONE);

  // Sample buffer: write port for capture, registered read port for the dump (block RAM).
  logic [WIDTH-1:0] mem [DEPTH];
  logic [AW-1:0]    rd_addr;
  logic [WIDTH-1:0] rd_data;

  always_ff @(posedge clk) begin
    if (we) mem[wr_ptr] <= probe;
    rd_data <= mem[rd_addr];
  end

  // ---------------------------------------------------------------- replies
  typedef enum logic [2:0] {T_IDLE, T_ONE, T_HDR, T_READ, T_WAIT, T_LATCH, T_DATA} tstate_t;

  tstate_t       tstate;
  logic [2:0]    hdr_idx;
  logic [AW:0]   samples_left;
  logic [PW-1:0] word;
  logic [7:0]    bytes_left;
  logic          can_send;
  logic          status_pend, dump_pend;  // 'S' / 'D' that arrived while a reply was going out

  assign dumping  = (tstate != T_IDLE);
  assign can_send = !tx_busy && !tx_start;

  function automatic logic [7:0] hdr_byte(input logic [2:0] i);
    case (i)
      3'd0:    hdr_byte = "I";
      3'd1:    hdr_byte = "L";
      3'd2:    hdr_byte = "A";
      3'd3:    hdr_byte = "1";
      3'd4:    hdr_byte = 8'(WIDTH);
      3'd5:    hdr_byte = 8'(AW);
      3'd6:    hdr_byte = 8'(PRETRIG % 256);
      default: hdr_byte = 8'(PRETRIG / 256);
    endcase
  endfunction

  always_ff @(posedge clk) begin
    tx_start <= 1'b0;
    if (rst) begin
      tstate       <= T_IDLE;
      tx_data      <= '0;
      hdr_idx      <= '0;
      samples_left <= '0;
      word         <= '0;
      bytes_left   <= '0;
      rd_addr      <= '0;
      status_pend  <= 1'b0;
      dump_pend    <= 1'b0;
    end else begin
      if (status_req) status_pend <= 1'b1;
      if (dump_req)   dump_pend   <= 1'b1;
      case (tstate)
        T_IDLE: begin
          // an 'A' waiting for this idle cycle goes first: a 'D' after it then sees "not done"
          if (arm_pend) begin
            // nothing: the capture block arms now
          end else if (status_req || status_pend) begin
            status_pend <= 1'b0;
            tx_data     <= {5'b0, done, triggered, armed};
            tstate      <= T_ONE;
          end else if ((dump_req || dump_pend) && !done) begin
            dump_pend <= 1'b0;
            tx_data   <= "!";
            tstate    <= T_ONE;
          end else if (dump_req || dump_pend) begin
            dump_pend <= 1'b0;
            hdr_idx   <= '0;
            tstate    <= T_HDR;
          end
        end
        T_ONE: begin
          if (can_send) begin
            tx_start <= 1'b1;
            tstate   <= T_IDLE;
          end
        end
        T_HDR: begin
          if (can_send) begin
            tx_start <= 1'b1;
            tx_data  <= hdr_byte(hdr_idx);
            hdr_idx  <= hdr_idx + 1'b1;
            if (hdr_idx == 3'(HDR_BYTES - 1)) begin
              rd_addr      <= wr_ptr;  // oldest sample: the buffer is exactly full
              samples_left <= (AW + 1)'(DEPTH);
              tstate       <= T_READ;
            end
          end
        end
        T_READ:  tstate <= T_WAIT;   // rd_addr settles
        T_WAIT:  tstate <= T_LATCH;  // rd_data <= mem[rd_addr]
        T_LATCH: begin
          word       <= PW'(rd_data);
          bytes_left <= 8'(NB);
          tstate     <= T_DATA;
        end
        default: begin  // T_DATA
          if (can_send) begin
            tx_start   <= 1'b1;
            tx_data    <= word[7:0];
            word       <= word >> 8;
            bytes_left <= bytes_left - 1'b1;
            if (bytes_left == 8'd1) begin
              samples_left <= samples_left - 1'b1;
              rd_addr      <= rd_addr + 1'b1;
              if (samples_left == (AW + 1)'(1)) tstate <= T_IDLE;
              else                              tstate <= T_READ;
            end
          end
        end
      endcase
    end
  end
endmodule
`default_nettype wire
