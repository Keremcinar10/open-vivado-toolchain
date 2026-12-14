`default_nettype none
`timescale 1ns / 1ps
// basys3_ila_top with small parameters, driven through RsRx/RsTx like the PC would:
// trigger on count == 0x0020, check the dump (header, consecutive counts, switch/button bits),
// then sample every clock (sw[15]) and check that counts repeat CLK_DIV times.
// The first dump is written to ila_dump.bin (raw, as a terminal would save it) and
// ila_dump.hex (text) in the working directory, for the ila_to_vcd test.
module tb_basys3_ila_top;
  localparam int CLK_DIV = 4;
  localparam int CPB     = 8;
  localparam int DEPTH   = 16;
  localparam int PRETRIG = 4;
  localparam int BIT_NS  = CPB * 10;
  localparam int NB      = 3;

  logic        clk = 1'b0;
  logic [15:0] sw = 16'h0005;
  logic        btnC = 1'b1, btnU = 1'b0, btnD = 1'b0, btnL = 1'b0, btnR = 1'b1;
  logic        host_tx = 1'b1;
  wire         RsTx;
  wire  [15:0] led;
  int          errors = 0;

  logic [7:0] rxbuf [4096];
  int         rxn = 0;
  int         rx_rd = 0;

  basys3_ila_top #(
      .CLK_DIV(CLK_DIV), .CLKS_PER_BIT(CPB), .DEPTH(DEPTH), .PRETRIG(PRETRIG)
  ) dut (
      .clk(clk), .sw(sw), .btnC(btnC), .btnU(btnU), .btnD(btnD), .btnL(btnL), .btnR(btnR),
      .RsRx(host_tx), .RsTx(RsTx), .led(led)
  );

  always #5 clk = ~clk;

  // PC side of the UART.
  always begin
    logic [7:0] b;
    @(negedge RsTx);
    #(BIT_NS / 2);
    for (int i = 0; i < 8; i++) begin
      #(BIT_NS);
      b[i] = RsTx;
    end
    #(BIT_NS);
    if (RsTx !== 1'b1) begin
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

  task automatic send_word(input logic [7:0] cmd, input logic [23:0] w);
    send(cmd);
    for (int i = 0; i < NB; i++) send(8'(w >> (8 * i)));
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

  task automatic wait_done();
    int t;
    t = 0;
    repeat (2 * CPB) @(posedge clk);  // let the 'A' command land
    while (!led[2] && t < 20000) begin
      @(posedge clk);
      t++;
    end
    if (!led[2]) begin
      $display("ERROR: capture never finished");
      errors++;
    end
  endtask

  // Reads a whole dump into samples[]; returns the index of its first byte in rxbuf.
  logic [23:0] samples [DEPTH];
  task automatic dump(output int first_byte);
    logic [7:0] b;
    logic [7:0] exp_hdr [8];
    exp_hdr = '{"I", "L", "A", "1", 8'd24, 8'($clog2(DEPTH)), 8'(PRETRIG), 8'd0};
    send("D");
    first_byte = rx_rd;
    for (int i = 0; i < 8; i++) begin
      recv(b);
      if (b !== exp_hdr[i]) begin
        $display("ERROR: header byte %0d = %h, expected %h", i, b, exp_hdr[i]);
        errors++;
      end
    end
    for (int s = 0; s < DEPTH; s++) begin
      samples[s] = '0;
      for (int i = 0; i < NB; i++) begin
        recv(b);
        samples[s][8*i+:8] = b;
      end
    end
  endtask

  task automatic save(input int first_byte);
    int fb, fh;
    int n;
    n = 8 + DEPTH * NB;
    fb = $fopen("ila_dump.bin", "wb");
    fh = $fopen("ila_dump.hex", "w");
    for (int i = 0; i < n; i++) begin
      $fwrite(fb, "%c", rxbuf[first_byte + i]);
      $fwrite(fh, "%h%s", rxbuf[first_byte + i], (i % 16 == 15) ? "\n" : " ");
    end
    $fclose(fb);
    $fclose(fh);
  endtask

  initial begin
    int first;
    int repeats;

    repeat (20) @(posedge clk);  // the analyzer leaves its power-on reset after 15 clocks

    // 1) Trigger on count == 0x0020, one sample per counter step. The counter is held in
    //    reset (btnC) while the commands go out, so it cannot pass 0x0020 before arming.
    send_word("V", 24'h000020);
    send_word("M", 24'h00FFFF);
    send("A");
    repeat (2 * CPB) @(posedge clk);
    btnC = 1'b0;  // count up once per CLK_DIV clocks
    wait_done();
    if (led[2:0] !== 3'b110) begin
      $display("ERROR: LEDs %b, expected done+triggered", led[2:0]);
      errors++;
    end
    dump(first);
    save(first);
    for (int s = 0; s < DEPTH; s++) begin
      if (samples[s][15:0] !== 16'(16'h0020 - PRETRIG + s)) begin
        $display("ERROR: sample %0d count = %h, expected %h", s, samples[s][15:0],
                 16'(16'h0020 - PRETRIG + s));
        errors++;
      end
      // {btnC,btnU,btnL,btnR,btnD} = 00010, sw[2:0] = 101
      if (samples[s][23:16] !== 8'b00010_101) begin
        $display("ERROR: sample %0d inputs = %b", s, samples[s][23:16]);
        errors++;
      end
    end

    // 2) Sample every clock (sw[15]), trigger at once: each count is seen CLK_DIV times.
    sw[15] = 1'b1;
    send_word("M", 24'h000000);
    send("A");
    wait_done();
    dump(first);
    repeats = 0;
    for (int s = 1; s < DEPTH; s++) begin
      if (samples[s][15:0] == samples[s-1][15:0]) repeats++;
      else if (samples[s][15:0] !== samples[s-1][15:0] + 1'b1) begin
        $display("ERROR: sample %0d count jumps %h -> %h", s, samples[s-1][15:0],
                 samples[s][15:0]);
        errors++;
      end
    end
    if (repeats != (DEPTH - 1) - (DEPTH - 1) / CLK_DIV && repeats != (DEPTH - 1) - DEPTH / CLK_DIV)
    begin
      $display("ERROR: %0d repeated samples for CLK_DIV %0d", repeats, CLK_DIV);
      errors++;
    end

    if (errors == 0) $display("TEST PASSED");
    else $display("TEST FAILED: %0d errors", errors);
    $finish;
  end
endmodule
`default_nettype wire
