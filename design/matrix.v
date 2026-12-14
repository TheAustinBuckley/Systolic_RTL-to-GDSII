`timescale 1ns / 1ps

// Outputs remain zero until cycle 7 completes, then hold until reset/start.
// No procedural loop performs matrix multiplication: nine PEs are explicit.
module Matrix (
    input  wire       clk,
    input  wire       reset,
    input  wire       start,
    input  wire [5:0] bias,
    input  wire [7:0] a00, a01, a02, a10, a11, a12, a20, a21, a22,
    input  wire [7:0] b00, b01, b02, b10, b11, b12, b20, b21, b22,
    output reg       busy,
    output reg       done,
    output wire [7:0] c00, c01, c02, c10, c11, c12, c20, c21, c22
);
    // Boundary streams are combinational selections of the saved matrices.
    // reg permits procedural assignment here; no boundary flip-flops are added.
    reg [7:0] row0_a, row1_a, row2_a;
    reg [7:0] col0_b, col1_b, col2_b;
    wire [7:0] aout00, aout01, aout10, aout11, aout20, aout21;
    wire [7:0] bout00, bout01, bout02, bout10, bout11, bout12;
    wire [7:0] acc00, acc01, acc02, acc10, acc11, acc12, acc20, acc21, acc22;

    reg [5:0] saved_bias;
    reg [7:0] saved_a00, saved_a01, saved_a02, saved_a10, saved_a11, saved_a12,
              saved_a20, saved_a21, saved_a22;
    reg [7:0] saved_b00, saved_b01, saved_b02, saved_b10, saved_b11, saved_b12,
              saved_b20, saved_b21, saved_b22;
    // The value of cycles BEFORE an edge selects the operands consumed there.
    reg [2:0] cycles;
    wire pe_reset = reset || (start && !busy);

    // A travels right and B travels down, advancing one PE per rising edge.
    // Each PE separately rounds/saturates its product and accumulator sum.
    // Forwarding outputs at the array's outer edges are intentionally unused.
    PE_CFloat8 bx00 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(row0_a), .b(col0_b), .aout(aout00), .bout(bout00), .acc(acc00));
    PE_CFloat8 bx01 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(aout00), .b(col1_b), .aout(aout01), .bout(bout01), .acc(acc01));
    PE_CFloat8 bx02 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(aout01), .b(col2_b), .aout(),       .bout(bout02), .acc(acc02));

    PE_CFloat8 bx10 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(row1_a), .b(bout00), .aout(aout10), .bout(bout10), .acc(acc10));
    PE_CFloat8 bx11 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(aout10), .b(bout01), .aout(aout11), .bout(bout11), .acc(acc11));
    PE_CFloat8 bx12 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(aout11), .b(bout02), .aout(),       .bout(bout12), .acc(acc12));

    PE_CFloat8 bx20 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(row2_a), .b(bout10), .aout(aout20), .bout(),       .acc(acc20));
    PE_CFloat8 bx21 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(aout20), .b(bout11), .aout(aout21), .bout(),       .acc(acc21));
    PE_CFloat8 bx22 (.clk(clk), .reset(pe_reset), .bias(saved_bias), .a(aout21), .b(bout12), .aout(),       .bout(),       .acc(acc22));

    always @* begin
        row0_a = 8'h00; row1_a = 8'h00; row2_a = 8'h00;
        col0_b = 8'h00; col1_b = 8'h00; col2_b = 8'h00;
        if (busy) begin
            case (cycles)
                3'd1: begin
                    row0_a = saved_a00;
                    col0_b = saved_b00;
                end
                3'd2: begin
                    row0_a = saved_a01; row1_a = saved_a10;
                    col0_b = saved_b10; col1_b = saved_b01;
                end
                3'd3: begin
                    row0_a = saved_a02; row1_a = saved_a11; row2_a = saved_a20;
                    col0_b = saved_b20; col1_b = saved_b11; col2_b = saved_b02;
                end
                3'd4: begin
                    row1_a = saved_a12; row2_a = saved_a21;
                    col1_b = saved_b21; col2_b = saved_b12;
                end
                3'd5: begin
                    row2_a = saved_a22;
                    col2_b = saved_b22;
                end
                default: begin end // Keep all six zero-padding defaults.
            endcase
        end
    end

    // Hide partial sums. At the cycle-7 edge, PE(2,2) and done update together.
    // These combinational assignments expose the NEW accumulator values after
    // register updates settle, with no eighth computation cycle. Registering
    // c22 <= acc22 at that same edge would instead capture its previous sum.
    // Idle padding leaves every accumulator stable while done remains high.
    assign c00 = done ? acc00 : 8'h00;
    assign c01 = done ? acc01 : 8'h00;
    assign c02 = done ? acc02 : 8'h00;
    assign c10 = done ? acc10 : 8'h00;
    assign c11 = done ? acc11 : 8'h00;
    assign c12 = done ? acc12 : 8'h00;
    assign c20 = done ? acc20 : 8'h00;
    assign c21 = done ? acc21 : 8'h00;
    assign c22 = done ? acc22 : 8'h00;

    // Reset is synchronous and overrides start. A start while busy is ignored,
    // including on cycle 7; a new start may be accepted on the following edge.
    always @(posedge clk) begin
        if (reset) begin
            saved_bias <= 6'd0;
            cycles <= 3'd0;
            busy <= 1'b0;
            done <= 1'b0;
            saved_a00 <= 8'h00; saved_a01 <= 8'h00; saved_a02 <= 8'h00;
            saved_a10 <= 8'h00; saved_a11 <= 8'h00; saved_a12 <= 8'h00;
            saved_a20 <= 8'h00; saved_a21 <= 8'h00; saved_a22 <= 8'h00;
            saved_b00 <= 8'h00; saved_b01 <= 8'h00; saved_b02 <= 8'h00;
            saved_b10 <= 8'h00; saved_b11 <= 8'h00; saved_b12 <= 8'h00;
            saved_b20 <= 8'h00; saved_b21 <= 8'h00; saved_b22 <= 8'h00;
        end else if (start && !busy) begin
            saved_bias <= bias;
            saved_a00 <= a00; saved_a01 <= a01; saved_a02 <= a02;
            saved_a10 <= a10; saved_a11 <= a11; saved_a12 <= a12;
            saved_a20 <= a20; saved_a21 <= a21; saved_a22 <= a22;
            saved_b00 <= b00; saved_b01 <= b01; saved_b02 <= b02;
            saved_b10 <= b10; saved_b11 <= b11; saved_b12 <= b12;
            saved_b20 <= b20; saved_b21 <= b21; saved_b22 <= b22;
            busy <= 1'b1;
            done <= 1'b0;
            cycles <= 3'd1; // Prepare cycle 1; this edge only resets the PEs.
        end else if (busy) begin
            if (cycles == 3'd7) begin
                busy <= 1'b0;
                done <= 1'b1;
                cycles <= 3'd0;
            end else begin
                cycles <= cycles + 3'd1;
            end
        end
        // Otherwise hold saved inputs, control state, and completion status.
    end
endmodule
