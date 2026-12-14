`default_nettype none
`timescale 1ns / 1ps
// ila_core (WIDTH=12, DEPTH=16, PRETRIG=4) driven over its UART like a host would.
// The probe is a counter that advances on every sample, so a dump must hold consecutive values
// with the trigger sample at index PRETRIG. Checks: status/'!' replies, header, value+mask
// trigger, rising-edge trigger, force trigger on an impossible condition, re-arming, 'S'/'A'
// queued behind a dump, recovery from a truncated V/M/E payload.
module tb_ila_core;
  localparam int WIDTH   = 12;
  localparam int DEPTH   = 16;
  localparam int PRETRIG = 4;
  localparam int CPB     = 8;
  localparam int BIT_NS  = CPB * 10;

  logic             clk = 1'b0;
  logic             rst = 1'b1;
  logic [WIDTH-1:0] ctr = '0;
  logic             sample_en = 1'b0;
  logic             host_tx = 1'b1;  // host -> ILA
  wire              ila_tx;          // ILA -> host
  wire              armed, triggered, done;
  int               errors = 0;

  logic [7:0] rxbuf [4096];
  int         rxn = 0;
  int         rx_rd = 0;

  ila_core #(.WIDTH(WIDTH), .DEPTH(DEPTH), .PRETRIG(PRETRIG), .CLKS_PER_BIT(CPB)) dut (
      .clk(clk), .rst(rst), .probe(ctr), .sample_en(sample_en),
      .rx(host_tx), .tx(ila_tx), .armed(armed), .triggered(triggered), .done(done)
  );

  always #5 clk = ~clk;

  // Sample every other cycle; the counter advances once per sample.
  always @(posedge clk) begin
    sample_en <= !sample_en;
    if (sample_en) ctr <= ctr + 1'b1;
  end

  // Host UART receiver.
  always begin
    logic [7:0] b;
    @(negedge ila_tx);
    #(BIT_NS / 2);
    for (int i = 0; i < 8; i++) begin
      #(BIT_NS);
      b[i] = ila_tx;
    end
    #(BIT_NS);
    if (ila_tx !== 1'b1) begin
      $display("ERROR: bad stop bit");
      errors++;
    end
    rxbuf[rxn] = b;
    rxn++;
  end

  task automatic send(input logic [7:0] b);
    host_tx = 1'b0;
    #(BIT_NS);
    for (int i = 0; i < 8; i++) begin
      host_tx = b[i];
      #(BIT_NS);
    end
    host_tx = 1'b1;
    #(BIT_NS);
  endtask

  task automatic send_word(input logic [7:0] cmd, input logic [WIDTH-1:0] w);
    send(cmd);
    send(w[7:0]);
    send(8'(w >> 8));
  endtask

  task automatic recv(output logic [7:0] b);
    int t;
    t = 0;
    while (rx_rd >= rxn && t < 100) begin
      #(BIT_NS);
      t++;
    end
    if (rx_rd >= rxn) begin
      $display("ERROR: no reply byte");
      errors++;
      b = 'x;
    end else begin
      b = rxbuf[rx_rd];
      rx_rd++;
    end
  endtask

  task automatic expect_byte(input logic [7:0] exp, input string what);
    logic [7:0] b;
    recv(b);
    if (b !== exp) begin
      $display("ERROR (%s): got %h, expected %h", what, b, exp);
      errors++;
    end
  endtask

  task automatic wait_done();
    int t;
    t = 0;
    // the last command byte is taken mid stop bit + synchronizer delay: let 'A' land first
    repeat (2 * CPB) @(posedge clk);
    while (!done && t < 20000) begin
      @(posedge clk);
      t++;
    end
    if (!done) begin
      $display("ERROR: capture never finished");
      errors++;
    end
  endtask

  // Dump and check: header, consecutive samples; returns the trigger sample.
  task automatic dump_check(input bit send_d, output logic [WIDTH-1:0] trig);
    logic [7:0]       lo, hi;
    logic [WIDTH-1:0] s, first;
    if (send_d) send("D");
    expect_byte("I", "hdr0");
    expect_byte("L", "hdr1");
    expect_byte("A", "hdr2");
    expect_byte("1", "hdr3");
    expect_byte(8'(WIDTH), "width");
    expect_byte(8'($clog2(DEPTH)), "log2 depth");
    expect_byte(8'(PRETRIG), "pretrig lo");
    expect_byte(8'h00, "pretrig hi");
    first = '0;
    trig  = '0;
    for (int i = 0; i < DEPTH; i++) begin
      recv(lo);
      recv(hi);
      s = {hi[WIDTH-9:0], lo};
      if (hi[7:WIDTH-8] !== '0) begin
        $display("ERROR: unused probe bits set in sample %0d", i);
        errors++;
      end
      if (i == 0) first = s;
      else if (s !== WIDTH'(first + i)) begin
        $display("ERROR: sample %0d = %h, expected %h", i, s, WIDTH'(first + i));
        errors++;
      end
      if (i == PRETRIG) trig = s;
    end
  endtask

  initial begin
    logic [WIDTH-1:0] trig;

    repeat (5) @(posedge clk);
    rst = 1'b0;
    repeat (5) @(posedge clk);

    // Idle: status 0, no dump yet.
    send("S");
    expect_byte(8'h00, "status idle");
    send("D");
    expect_byte("!", "dump before capture");

    // 1) Value/mask trigger on 0x2A5 (low 10 bits compared).
    send_word("V", 12'h2A5);
    send_word("M", 12'h3FF);
    send("A");
    wait_done();
    send("S");
    expect_byte(8'h06, "status done+triggered");
    dump_check(1, trig);
    if (trig[9:0] !== 10'h2A5) begin
      $display("ERROR: value trigger at %h", trig);
      errors++;
    end

    // 2) Rising edge of bit 5 (mask off): trigger where ctr goes ..1F -> ..20.
    send_word("M", 12'h000);
    send_word("E", 12'h020);
    send("A");
    wait_done();
    dump_check(1, trig);
    if (trig[5:0] !== 6'h20) begin
      $display("ERROR: edge trigger at %h", trig);
      errors++;
    end

    // 3) Impossible trigger (bit 0 must be 0 and rise): stays armed until 'T'.
    send_word("V", 12'h000);
    send_word("M", 12'h001);
    send_word("E", 12'h001);
    send("A");
    repeat (300) @(posedge clk);
    send("S");
    expect_byte(8'h01, "status armed, waiting");
    send("T");
    wait_done();
    send("S");
    expect_byte(8'h06, "status after force");
    dump_check(1, trig);

    // 4) 'S' sent while a dump goes out is answered after the dump.
    send("D");
    send("S");
    dump_check(0, trig);
    expect_byte(8'h06, "status queued behind a dump");

    // 5) 'A' sent while a dump goes out re-arms after it (trigger is still impossible).
    send("D");
    send("A");
    dump_check(0, trig);
    send("S");
    expect_byte(8'h01, "armed by the queued 'A'");
    send("T");
    wait_done();

    // 6) A payload cut short ('V' + 1 of 2 bytes) is dropped after a pause; 'S' works again.
    send("V");
    send(8'h12);
    #(20 * BIT_NS);
    send("S");
    expect_byte(8'h06, "status after a truncated payload");

    if (rx_rd != rxn) begin
      $display("ERROR: %0d unexpected reply bytes", rxn - rx_rd);
      errors++;
    end
    if (errors == 0) $display("TEST PASSED");
    else $display("TEST FAILED: %0d errors", errors);
    $finish;
  end
endmodule
`default_nettype wire
