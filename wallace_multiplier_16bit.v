module compressor_4to2(
    input  wire [31:0] a,
    input  wire [31:0] b,
    input  wire [31:0] c,
    input  wire [31:0] d,
    output wire [31:0] sum,
    output wire [31:0] carry
);
    wire [31:0] s1, c1, s2, c2;
    assign s1 = a ^ b ^ c;
    assign c1 = (a & b) | (a & c) | (b & c);
    assign s2 = s1 ^ d ^ (c1 << 1);
    assign c2 = (s1 & d) | (s1 & (c1 << 1)) | (d & (c1 << 1));
    assign sum = s2;
    assign carry = c2 << 1;
endmodule

// -----------------------------------------------------
// 16-bit Pipelined Wallace Multiplier (corrected)
// -----------------------------------------------------
module wallace_multiplier_16bit(
    input  wire        clk,
    input  wire        rst,
    input  wire [15:0] a,
    input  wire [15:0] b,
    output reg  [31:0] product
);
    // -------------------------------
    // Stage 1: Partial Product Generation
    // -------------------------------
    wire [31:0] pp [15:0];
    genvar gi, gj;
    generate
        for (gi = 0; gi < 16; gi = gi + 1) begin : PP_GEN
            wire [15:0] pp_row;
            for (gj = 0; gj < 16; gj = gj + 1) begin : AND_ARRAY
                assign pp_row[gj] = a[gj] & b[gi];
            end
            assign pp[gi] = ({16'b0, pp_row} << gi);
        end
    endgenerate

    // register partial products
    reg [31:0] pp_reg [15:0];
    integer idx;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (idx = 0; idx < 16; idx = idx + 1)
                pp_reg[idx] <= 32'd0;
        end else begin
            for (idx = 0; idx < 16; idx = idx + 1)
                pp_reg[idx] <= pp[idx];
        end
    end

    // -------------------------------
    // Stage 2: Wallace Tree Reduction
    // -------------------------------
    wire [31:0] l1_sum_w [3:0];
    wire [31:0] l1_carry_w [3:0];

    generate
        for (gi = 0; gi < 16; gi = gi + 4) begin : LEVEL1
            compressor_4to2 comp_l1 (
                .a(pp_reg[gi]),
                .b(pp_reg[gi+1]),
                .c(pp_reg[gi+2]),
                .d(pp_reg[gi+3]),
                .sum(l1_sum_w[gi/4]),
                .carry(l1_carry_w[gi/4])
            );
        end
    endgenerate

    // Pipeline registers for level1 outputs
    reg [31:0] l1_sum_reg [3:0];
    reg [31:0] l1_carry_reg [3:0];
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            for (idx = 0; idx < 4; idx = idx + 1) begin
                l1_sum_reg[idx] <= 32'd0;
                l1_carry_reg[idx] <= 32'd0;
            end
        end else begin
            for (idx = 0; idx < 4; idx = idx + 1) begin
                l1_sum_reg[idx] <= l1_sum_w[idx];
                l1_carry_reg[idx] <= l1_carry_w[idx];
            end
        end
    end

    // Level 2: compress pairs of level1 results
    wire [31:0] l2_sum_w [1:0];
    wire [31:0] l2_carry_w [1:0];

    compressor_4to2 comp_l2_0 (
        .a(l1_sum_reg[0]),
        .b(l1_carry_reg[0]),
        .c(l1_sum_reg[1]),
        .d(l1_carry_reg[1]),
        .sum(l2_sum_w[0]),
        .carry(l2_carry_w[0])
    );

    compressor_4to2 comp_l2_1 (
        .a(l1_sum_reg[2]),
        .b(l1_carry_reg[2]),
        .c(l1_sum_reg[3]),
        .d(l1_carry_reg[3]),
        .sum(l2_sum_w[1]),
        .carry(l2_carry_w[1])
    );

    // Pipeline registers for level2
    reg [31:0] l2_sum_reg [1:0];
    reg [31:0] l2_carry_reg [1:0];
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            l2_sum_reg[0] <= 32'd0;
            l2_sum_reg[1] <= 32'd0;
            l2_carry_reg[0] <= 32'd0;
            l2_carry_reg[1] <= 32'd0;
        end else begin
            l2_sum_reg[0] <= l2_sum_w[0];
            l2_sum_reg[1] <= l2_sum_w[1];
            l2_carry_reg[0] <= l2_carry_w[0];
            l2_carry_reg[1] <= l2_carry_w[1];
        end
    end

    // Reduce L2 outputs into L3 (one more compressor)
    wire [31:0] l3_sum_w;
    wire [31:0] l3_carry_w;
    compressor_4to2 comp_l3 (
        .a(l2_sum_reg[0]),
        .b(l2_carry_reg[0]),
        .c(l2_sum_reg[1]),
        .d(l2_carry_reg[1]),
        .sum(l3_sum_w),
        .carry(l3_carry_w)
    );

    reg [31:0] l3_sum_reg;
    reg [31:0] l3_carry_reg;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            l3_sum_reg <= 32'd0;
            l3_carry_reg <= 32'd0;
        end else begin
            l3_sum_reg <= l3_sum_w;
            l3_carry_reg <= l3_carry_w;
        end
    end

    // -------------------------------
    // Stage 3: Final Addition
    // -------------------------------
    wire [31:0] final_result;

    // FIXED: Removed duplicate CLA and trailing comma
    carry_look_ahead_32bit cla_final (
        .A(l3_sum_reg),
        .B(l3_carry_reg),
        .Cin(1'b0),
        .S(final_result),
        .Cout()
    );
    
    always @(posedge clk or posedge rst) begin
        if (rst)
            product <= 32'd0;
        else
            product <= final_result;
    end
endmodule

module partial_full_adder (
    input  wire A,
    input  wire B,
    input  wire Cin,
    output wire S,
    output wire P,
    output wire G
);
    assign S = A ^ B ^ Cin;
    assign P = A ^ B;
    assign G = A & B;
endmodule

// ============================================================
// 4-bit Carry Lookahead Adder (basic CLA block)
// ============================================================
module carry_look_ahead_4bit (
    input  wire [3:0] A,
    input  wire [3:0] B,
    input  wire       Cin,
    output wire [3:0] S,
    output wire       Cout,
    output wire       P_group,
    output wire       G_group
);
    wire [3:0] P, G;
    wire c1, c2, c3;

    partial_full_adder PFA1 (.A(A[0]), .B(B[0]), .Cin(Cin), .S(S[0]), .P(P[0]), .G(G[0]));
    partial_full_adder PFA2 (.A(A[1]), .B(B[1]), .Cin(c1),  .S(S[1]), .P(P[1]), .G(G[1]));
    partial_full_adder PFA3 (.A(A[2]), .B(B[2]), .Cin(c2),  .S(S[2]), .P(P[2]), .G(G[2]));
    partial_full_adder PFA4 (.A(A[3]), .B(B[3]), .Cin(c3),  .S(S[3]), .P(P[3]), .G(G[3]));

    assign c1   = G[0] | (P[0] & Cin);
    assign c2   = G[1] | (P[1] & G[0]) | (P[1] & P[0] & Cin);
    assign c3   = G[2] | (P[2] & G[1]) | (P[2] & P[1] & G[0]) | (P[2] & P[1] & P[0] & Cin);
    assign Cout = G[3] | (P[3] & G[2]) | (P[3] & P[2] & G[1]) |
                  (P[3] & P[2] & P[1] & G[0]) |
                  (P[3] & P[2] & P[1] & P[0] & Cin);

    assign P_group = &P;
    assign G_group = G[3] | (P[3] & G[2]) | (P[3] & P[2] & G[1]) |
                     (P[3] & P[2] & P[1] & G[0]);
endmodule

// ============================================================
// 32-bit Carry Lookahead Adder (8 × 4-bit blocks)
// ============================================================
module carry_look_ahead_32bit (
    input  wire [31:0] A,
    input  wire [31:0] B,
    input  wire        Cin,
    output wire [31:0] S,
    output wire        Cout
);
    wire [7:0] P_group, G_group;
    wire [8:0] C_block;
    assign C_block[0] = Cin;

    genvar i;
    generate
        for (i = 0; i < 8; i = i + 1) begin : CLA_4BIT_GEN
            carry_look_ahead_4bit CLA4 (
                .A(A[(i*4)+3 : (i*4)]),
                .B(B[(i*4)+3 : (i*4)]),
                .Cin(C_block[i]),
                .S(S[(i*4)+3 : (i*4)]),
                .Cout(),
                .P_group(P_group[i]),
                .G_group(G_group[i])
            );

            assign C_block[i+1] = G_group[i] | (P_group[i] & C_block[i]);
        end
    endgenerate

    assign Cout = C_block[8];
endmodule