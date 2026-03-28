`timescale 1ns / 1ps

module wallace_multiplier_16bit_tb;
  reg clk;
  reg rst;
  reg [15:0] A, B;
  wire [31:0] P_wallace;

  integer test_count;
  integer pass_count;
  integer fail_count;

  wallace_multiplier_16bit uut (
    .clk(clk),
    .rst(rst),
    .a(A),
    .b(B),
    .product(P_wallace)
  );

  // Clock generation
  initial begin
    clk = 0;
    forever #5 clk = ~clk;
  end

  // Test cases
  task test_mult;
    input [15:0] a_val;
    input [15:0] b_val;
    reg [31:0] expected;
    begin
      test_count = test_count + 1;
      expected = a_val * b_val;
      
      @(posedge clk);
      A <= a_val;
      B <= b_val;
      repeat(6) @(posedge clk);
      
      if (P_wallace === expected) begin
        $display("PASS: %d x %d = %d", a_val, b_val, P_wallace);
        pass_count = pass_count + 1;
      end else begin
        $display("FAIL: %d x %d = %d (expected %d)", a_val, b_val, P_wallace, expected);
        fail_count = fail_count + 1;
      end
    end
  endtask

  // Main test sequence
  initial begin
    // Initialize
    test_count = 0;
    pass_count = 0;
    fail_count = 0;
    rst = 1;
    A = 0;
    B = 0;
    
    #100;
    rst = 0;
    #100;
    
    $display("Starting Wallace Multiplier Tests...");
    
    // Test cases
    test_mult(16'd0, 16'd0);
    test_mult(16'd1, 16'd1);
    test_mult(16'd5, 16'd10);
    test_mult(16'd100, 16'd100);
    test_mult(16'd255, 16'd255);
    test_mult(16'd1000, 16'd1000);
    test_mult(16'd1234, 16'd5678);
    test_mult(16'd30000, 16'd40000);
    test_mult(16'd65535, 16'd1);
    test_mult(16'd65535, 16'd65535);
    
    // Summary
    $display("\nTest Summary:");
    $display("Total:  %0d", test_count);
    $display("Passed: %0d", pass_count);
    $display("Failed: %0d", fail_count);
    
    if (fail_count == 0) begin
      $display("ALL TESTS PASSED!");
    end else begin
      $display("SOME TESTS FAILED!");
    end
    
    #100;
    $finish;
  end
endmodule