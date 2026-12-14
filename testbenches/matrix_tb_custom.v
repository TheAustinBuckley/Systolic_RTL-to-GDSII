`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Module Name: matrix_tb_custom
// Description: Self-checking testbench for the ECE460M Lab 6 3x3 CFloat8 E4M3
//              systolic-array matrix multiplier (module Matrix).
//
// Coverage (Lab 6, Section e):
//   * All nine 8-bit outputs compared exactly (!==, so X/Z also fail).
//   * Reset: initial reset, reset mid-computation (abort), reset after done,
//     reset priority over start, no auto-restart after reset.
//   * Start acceptance: start accepted only when idle, ignored while busy
//     (in the middle of computation AND on computation cycle 7).
//   * Busy behavior: busy = 1 from the setup edge through cycle 6,
//     busy = 0 immediately after the cycle 7 edge.
//   * Done timing: done = 0 through cycle 6, done = 1 right after cycle 7.
//     Outputs are 00 during cycles 1-6.
//   * Output hold: outputs/done stay fixed while idle even when the external
//     matrix inputs and bias change.
//   * Restart: back-to-back operations with no reset, the new start being
//     accepted on the edge right after completion.
//   * Latching: external matrix inputs AND bias are changed every cycle after
//     setup; results must still use the latched values.
//   * Arithmetic: general signed/unsigned normal values, both zero encodings
//     (00 and 80), exact cancellation (+0 result), product and sum rounding
//     (ties-to-even, round-up carry into the exponent), separate (non-fused)
//     rounding, positive/negative saturation (product and accumulator),
//     E = 15 finite inputs, and every tested bias (9, 10, 11, 12).
//   * Randomized regression for bias 9..12 checked against a behavioral
//     reference model written with Verilog real arithmetic (testbench only).
//
// Directed expected values were computed by hand / with an exact rational
// reference model; the TB model is also cross-checked against them.
// Plain Verilog-2001 only (no SystemVerilog constructs).
//////////////////////////////////////////////////////////////////////////////////

module matrix_tb_custom;

    // ------------------------------------------------------------------
    // DUT signals
    // ------------------------------------------------------------------
    reg clk = 1'b0;
    reg reset = 1'b0, start = 1'b0;
    reg [5:0] bias = 6'd0;
    reg [7:0] a00 = 8'h00, a01 = 8'h00, a02 = 8'h00,
              a10 = 8'h00, a11 = 8'h00, a12 = 8'h00,
              a20 = 8'h00, a21 = 8'h00, a22 = 8'h00;
    reg [7:0] b00 = 8'h00, b01 = 8'h00, b02 = 8'h00,
              b10 = 8'h00, b11 = 8'h00, b12 = 8'h00,
              b20 = 8'h00, b21 = 8'h00, b22 = 8'h00;
    wire busy, done;
    wire [7:0] c00, c01, c02, c10, c11, c12, c20, c21, c22;

    wire [7:0] result [0:8];
    assign result[0] = c00; assign result[1] = c01; assign result[2] = c02;
    assign result[3] = c10; assign result[4] = c11; assign result[5] = c12;
    assign result[6] = c20; assign result[7] = c21; assign result[8] = c22;

    // ------------------------------------------------------------------
    // Testbench state
    // ------------------------------------------------------------------
    reg  [7:0] A_v   [0:8];   // matrix A for the current operation (row major)
    reg  [7:0] B_v   [0:8];   // matrix B for the current operation (row major)
    reg  [7:0] exp_v [0:8];   // expected C (row major)
    reg  [7:0] mdl_v [0:8];   // reference model C
    reg  [5:0] bias_v;        // bias for the current operation
    reg  [7:0] held  [0:8];   // snapshot used by the output-hold checks

    integer i, k, n, b_i;
    integer errors       = 0;
    integer tb_errors    = 0;  // reference model vs. hand-computed values
    integer test_num     = 0;
    integer test_err0    = 0;
    integer tests_failed = 0;
    integer random_ops   = 0;
    integer seed         = 460;
    reg     model_uf;          // reference model hit an (out-of-scope) underflow
    reg     scramble = 1'b0;   // randomize external inputs during computation

    always #5 clk = ~clk;

    Matrix DUT (
        .clk(clk), .reset(reset), .start(start), .bias(bias),
        .a00(a00), .a01(a01), .a02(a02),
        .a10(a10), .a11(a11), .a12(a12),
        .a20(a20), .a21(a21), .a22(a22),
        .b00(b00), .b01(b01), .b02(b02),
        .b10(b10), .b11(b11), .b12(b12),
        .b20(b20), .b21(b21), .b22(b22),
        .busy(busy), .done(done),
        .c00(c00), .c01(c01), .c02(c02),
        .c10(c10), .c11(c11), .c12(c12),
        .c20(c20), .c21(c21), .c22(c22)
    );

    // ==================================================================
    // Reference model (behavioral, testbench only)
    // ==================================================================
    // Decode a CFloat8 E4M3 encoding to a real value. E = 0 is zero.
    function real cf8_to_real;
        input [7:0] x;
        input [5:0] bs;
        integer e, bi, j;
        real v;
        begin
            e  = x[6:3];
            bi = bs;
            if (e == 0) begin
                cf8_to_real = 0.0;
            end else begin
                v = 1.0 + x[2:0] / 8.0;
                for (j = 0; j < e - bi; j = j + 1) v = v * 2.0;
                for (j = 0; j > e - bi; j = j - 1) v = v / 2.0;
                cf8_to_real = x[7] ? -v : v;
            end
        end
    endfunction

    // Round an exact real to CFloat8: nearest, ties-to-even on the magnitude,
    // saturate to 7F/FF, exact zero -> 00.
    function [7:0] real_to_cf8;
        input real v;
        input [5:0] bs;
        real m, sc, rem;
        integer e, fl, ex, bi;
        reg s;
        begin
            bi = bs;
            if (v == 0.0) begin
                real_to_cf8 = 8'h00;
            end else begin
                s = (v < 0.0);
                m = s ? -v : v;
                e = 0;
                while (m >= 2.0) begin m = m / 2.0; e = e + 1; end
                while (m <  1.0) begin m = m * 2.0; e = e - 1; end
                sc  = m * 8.0;          // in [8, 16)
                fl  = $rtoi(sc);        // truncate
                rem = sc - fl;
                if ((rem > 0.5) || ((rem == 0.5) && (fl % 2 == 1)))
                    fl = fl + 1;
                if (fl == 16) begin fl = 8; e = e + 1; end
                ex = e + bi;
                if (ex > 15) begin
                    real_to_cf8 = {s, 7'h7F};
                end else if (ex < 1) begin
                    real_to_cf8 = 8'h00;
                    model_uf = 1'b1;
                end else begin
                    real_to_cf8 = {s, ex[3:0], fl[2:0]};
                end
            end
        end
    endfunction

    // C = A*B with separately rounded products and sums, k = 0, 1, 2.
    task model_matmul;
        integer r, c, kk;
        reg [7:0] acc, p;
        begin
            model_uf = 1'b0;
            for (r = 0; r < 3; r = r + 1) begin
                for (c = 0; c < 3; c = c + 1) begin
                    acc = 8'h00;
                    for (kk = 0; kk < 3; kk = kk + 1) begin
                        p   = real_to_cf8(cf8_to_real(A_v[3*r+kk], bias_v) *
                                          cf8_to_real(B_v[3*kk+c], bias_v), bias_v);
                        acc = real_to_cf8(cf8_to_real(acc, bias_v) +
                                          cf8_to_real(p, bias_v), bias_v);
                    end
                    mdl_v[3*r+c] = acc;
                end
            end
        end
    endtask

    // ==================================================================
    // Helper tasks
    // ==================================================================
    task set_A;
        input [7:0] x0, x1, x2, x3, x4, x5, x6, x7, x8;
        begin
            A_v[0] = x0; A_v[1] = x1; A_v[2] = x2;
            A_v[3] = x3; A_v[4] = x4; A_v[5] = x5;
            A_v[6] = x6; A_v[7] = x7; A_v[8] = x8;
        end
    endtask

    task set_B;
        input [7:0] x0, x1, x2, x3, x4, x5, x6, x7, x8;
        begin
            B_v[0] = x0; B_v[1] = x1; B_v[2] = x2;
            B_v[3] = x3; B_v[4] = x4; B_v[5] = x5;
            B_v[6] = x6; B_v[7] = x7; B_v[8] = x8;
        end
    endtask

    task set_E;
        input [7:0] x0, x1, x2, x3, x4, x5, x6, x7, x8;
        begin
            exp_v[0] = x0; exp_v[1] = x1; exp_v[2] = x2;
            exp_v[3] = x3; exp_v[4] = x4; exp_v[5] = x5;
            exp_v[6] = x6; exp_v[7] = x7; exp_v[8] = x8;
        end
    endtask

    // Drive the DUT ports from A_v / B_v / bias_v.
    task apply_inputs;
        begin
            bias = bias_v;
            a00 = A_v[0]; a01 = A_v[1]; a02 = A_v[2];
            a10 = A_v[3]; a11 = A_v[4]; a12 = A_v[5];
            a20 = A_v[6]; a21 = A_v[7]; a22 = A_v[8];
            b00 = B_v[0]; b01 = B_v[1]; b02 = B_v[2];
            b10 = B_v[3]; b11 = B_v[4]; b12 = B_v[5];
            b20 = B_v[6]; b21 = B_v[7]; b22 = B_v[8];
        end
    endtask

    // Put garbage on every external matrix/bias input (does not touch start).
    task scramble_ports;
        begin
            bias = $random(seed);
            a00 = $random(seed); a01 = $random(seed); a02 = $random(seed);
            a10 = $random(seed); a11 = $random(seed); a12 = $random(seed);
            a20 = $random(seed); a21 = $random(seed); a22 = $random(seed);
            b00 = $random(seed); b01 = $random(seed); b02 = $random(seed);
            b10 = $random(seed); b11 = $random(seed); b12 = $random(seed);
            b20 = $random(seed); b21 = $random(seed); b22 = $random(seed);
        end
    endtask

    task begin_test;
        input [8*64-1:0] name;
        begin
            test_num  = test_num + 1;
            test_err0 = errors;
            $display("---- Test %0d: %0s (t=%0t)", test_num, name, $time);
        end
    endtask

    task end_test;
        begin
            if (errors == test_err0)
                $display("     PASS");
            else begin
                $display("     FAIL (%0d errors)", errors - test_err0);
                tests_failed = tests_failed + 1;
            end
        end
    endtask

    // Check busy/done levels (sample shortly after a clock edge).
    task check_ctrl;
        input exp_busy, exp_done;
        input [8*24-1:0] where;
        begin
            if (busy !== exp_busy || done !== exp_done) begin
                errors = errors + 1;
                $display("  ERROR [%0s] t=%0t: busy=%b done=%b, expected busy=%b done=%b",
                         where, $time, busy, done, exp_busy, exp_done);
            end
        end
    endtask

    // All nine outputs must be 00.
    task check_zero_outputs;
        input [8*24-1:0] where;
        begin
            for (i = 0; i < 9; i = i + 1)
                if (result[i] !== 8'h00) begin
                    errors = errors + 1;
                    $display("  ERROR [%0s] t=%0t: c%0d%0d = %02h, expected 00",
                             where, $time, i / 3, i % 3, result[i]);
                end
        end
    endtask

    // All nine outputs must equal exp_v.
    task check_results;
        input [8*24-1:0] where;
        begin
            for (i = 0; i < 9; i = i + 1)
                if (result[i] !== exp_v[i]) begin
                    errors = errors + 1;
                    $display("  ERROR [%0s] t=%0t: c%0d%0d expected %02h, got %02h",
                             where, $time, i / 3, i % 3, exp_v[i], result[i]);
                end
        end
    endtask

    // Cross-check the TB reference model against hand-computed expectations.
    task check_model;
        begin
            model_matmul;
            for (i = 0; i < 9; i = i + 1)
                if (mdl_v[i] !== exp_v[i]) begin
                    tb_errors = tb_errors + 1;
                    $display("  TB-MODEL NOTE: c%0d%0d hand=%02h model=%02h",
                             i / 3, i % 3, exp_v[i], mdl_v[i]);
                end
        end
    endtask

    // Setup cycle 0: drive inputs, pulse start for exactly one edge.
    // Leaves the TB just after the negedge following the setup edge.
    task start_op;
        begin
            @(negedge clk);
            apply_inputs;
            start = 1'b1;
            @(posedge clk); #1;             // setup edge (cycle 0)
            check_ctrl(1'b1, 1'b0, "setup");
            check_zero_outputs("setup");
            @(negedge clk);
            start = 1'b0;
            if (scramble) scramble_ports;
        end
    endtask

    // One computation cycle (1..6): busy stays high, outputs stay 00.
    task compute_cycle;
        input [31:0] cyc;
        begin
            @(posedge clk); #1;
            check_ctrl(1'b1, 1'b0, "compute 1-6");
            check_zero_outputs("compute 1-6");
            if (scramble) begin
                @(negedge clk);
                scramble_ports;
            end
        end
    endtask

    // Computation cycle 7: results valid immediately, busy=0, done=1.
    task final_cycle;
        begin
            @(posedge clk); #1;
            check_ctrl(1'b0, 1'b1, "cycle 7");
            check_results("cycle 7");
        end
    endtask

    // Complete operation with full timing checks.
    task run_op;
        begin
            start_op;
            for (n = 1; n <= 6; n = n + 1) compute_cycle(n);
            final_cycle;
        end
    endtask

    // Hold outputs for `cycles` edges while the inputs change and start = 0.
    task check_hold;
        input [31:0] cycles;
        integer h;
        begin
            for (i = 0; i < 9; i = i + 1) held[i] = result[i];
            for (h = 0; h < cycles; h = h + 1) begin
                @(negedge clk);
                scramble_ports;
                @(posedge clk); #1;
                check_ctrl(1'b0, 1'b1, "hold");
                for (i = 0; i < 9; i = i + 1)
                    if (result[i] !== held[i]) begin
                        errors = errors + 1;
                        $display("  ERROR [hold] t=%0t: c%0d%0d changed %02h -> %02h",
                                 $time, i / 3, i % 3, held[i], result[i]);
                    end
            end
        end
    endtask

    // Apply a synchronous reset for one edge and check the cleared state.
    task do_reset;
        begin
            @(negedge clk);
            reset = 1'b1;
            @(posedge clk); #1;
            check_ctrl(1'b0, 1'b0, "reset");
            check_zero_outputs("reset");
            @(negedge clk);
            reset = 1'b0;
        end
    endtask

    // Random CFloat8 encoding for the random regression. Exponents are kept
    // within bias-2 .. bias+3 so no exact product/sum underflows (the lab
    // excludes underflow), while saturation is still reachable.
    function [7:0] rand_cf8;
        input [5:0] bs;
        reg [31:0] r;
        integer ex;
        begin
            r = $random(seed);
            if (r[3:0] < 4'd3) begin
                rand_cf8 = r[4] ? 8'h80 : 8'h00;       // both zero encodings
            end else begin
                ex = bs - 2 + (r[15:8] % 6);
                rand_cf8 = {r[5], ex[3:0], r[18:16]};
            end
        end
    endfunction

    // ==================================================================
    // Test sequence
    // ==================================================================
    initial begin
        $display("==== ECE460M Lab 6 custom Matrix testbench ====");

        // --------------------------------------------------------------
        begin_test("Power-on reset clears state");
        reset = 1'b1;
        repeat (2) @(posedge clk);
        #1;
        check_ctrl(1'b0, 1'b0, "power-on reset");
        check_zero_outputs("power-on reset");
        @(negedge clk);
        reset = 1'b0;
        end_test;

        // --------------------------------------------------------------
        begin_test("Idle without start: no activity");
        for (k = 0; k < 5; k = k + 1) begin
            @(negedge clk);
            scramble_ports;
            @(posedge clk); #1;
            check_ctrl(1'b0, 1'b0, "idle");
            check_zero_outputs("idle");
        end
        end_test;

        // --------------------------------------------------------------
        begin_test("Reset has priority over start");
        bias_v = 6'd10;
        set_A(8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50);
        set_B(8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50, 8'h50);
        @(negedge clk);
        apply_inputs;
        reset = 1'b1; start = 1'b1;
        @(posedge clk); #1;
        check_ctrl(1'b0, 1'b0, "reset+start");
        check_zero_outputs("reset+start");
        @(negedge clk);
        reset = 1'b0; start = 1'b0;
        repeat (9) begin
            @(posedge clk); #1;
            check_ctrl(1'b0, 1'b0, "after reset+start");
            check_zero_outputs("after reset+start");
        end
        end_test;

        // --------------------------------------------------------------
        // General functionality
        // --------------------------------------------------------------
        begin_test("G1 positive normals, bias 10");
        bias_v = 6'd10;
        set_A(8'h50, 8'h58, 8'h5C,     // 1    2    3
              8'h60, 8'h62, 8'h64,     // 4    5    6
              8'h66, 8'h48, 8'h40);    // 7    0.5  0.25
        set_B(8'h50, 8'h00, 8'h58,     // 1    0    2
              8'h48, 8'h50, 8'h50,     // 0.5  1    1
              8'h5C, 8'h58, 8'h4C);    // 3    2    0.75
        set_E(8'h6B, 8'h68, 8'h64,     // 11   8    6
              8'h74, 8'h70, 8'h71,     // 24   16   18
              8'h68, 8'h50, 8'h6E);    // 8    1    14
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Output hold while inputs/bias change");
        check_hold(12);
        end_test;

        // --------------------------------------------------------------
        begin_test("G2 signed normals, bias 12 (restart)");
        bias_v = 6'd12;
        set_A(8'h60, 8'hE8, 8'h64,     // 1    -2    1.5
              8'hE0, 8'h58, 8'h6C,     // -1   0.5   3
              8'h68, 8'hEC, 8'hD0);    // 2    -3    -0.25
        set_B(8'hE0, 8'h68, 8'h60,     // -1   2     1
              8'h58, 8'hE0, 8'h68,     // 0.5  -1    2
              8'h60, 8'h5C, 8'hE8);    // 1    0.75  -2
        set_E(8'hD8, 8'h72, 8'hF4,     // -0.5  5    -6
              8'h70, 8'hD0, 8'hF4,     // 4     -0.25 -6
              8'hEF, 8'h76, 8'hEE);    // -3.75 7    -3.5
        check_model;
        run_op;                         // restart after hold, no reset
        end_test;

        // --------------------------------------------------------------
        begin_test("G3 identity A (C = B), bias 9, back-to-back");
        bias_v = 6'd9;
        set_A(8'h48, 8'h00, 8'h00,
              8'h00, 8'h48, 8'h00,
              8'h00, 8'h00, 8'h48);    // identity at bias 9
        set_B(8'h4A, 8'hDC, 8'h3C,     // 1.25  -6     0.375
              8'h62, 8'hC6, 8'h38,     // 10    -0.875 0.25
              8'hD4, 8'h57, 8'h48);    // -3    3.75   1
        set_E(8'h4A, 8'hDC, 8'h3C,
              8'h62, 8'hC6, 8'h38,
              8'hD4, 8'h57, 8'h48);
        check_model;
        run_op;   // start_op begins at the next negedge -> accepted on the
                  // rising edge immediately after the previous completion
        end_test;

        // --------------------------------------------------------------
        begin_test("G4 all-negative inputs, bias 11");
        bias_v = 6'd11;
        set_A(8'hD8, 8'hE0, 8'hD0,     // -1    -2  -0.5
              8'hE4, 8'hD8, 8'hDC,     // -3    -1  -1.5
              8'hC8, 8'hE8, 8'hD8);    // -0.25 -4  -1
        set_B(8'hE0, 8'hD8, 8'hD0,     // -2    -1    -0.5
              8'hD8, 8'hD4, 8'hE4,     // -1    -0.75 -3
              8'hE2, 8'hE0, 8'hD8);    // -2.5  -2    -1
        set_E(8'h6A, 8'h66, 8'h6E,     // 5   3.5  7
              8'h73, 8'h6E, 8'h6C,     // 11  7    6
              8'h6E, 8'h6A, 8'h75);    // 7   5    13
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        // Protocol edge cases
        // --------------------------------------------------------------
        begin_test("Latched inputs: ports+bias scrambled after setup");
        // G2 data at bias 12; every cycle after setup, all 18 matrix inputs
        // and the bias are replaced with random values (including bias 9-12).
        bias_v = 6'd12;
        set_A(8'h60, 8'hE8, 8'h64, 8'hE0, 8'h58, 8'h6C, 8'h68, 8'hEC, 8'hD0);
        set_B(8'hE0, 8'h68, 8'h60, 8'h58, 8'hE0, 8'h68, 8'h60, 8'h5C, 8'hE8);
        set_E(8'hD8, 8'h72, 8'hF4, 8'h70, 8'hD0, 8'hF4, 8'hEF, 8'h76, 8'hEE);
        scramble = 1'b1;
        run_op;
        scramble = 1'b0;
        end_test;

        // --------------------------------------------------------------
        begin_test("Latched bias only: bias changed 12 -> 9 after setup");
        set_E(8'hD8, 8'h72, 8'hF4, 8'h70, 8'hD0, 8'hF4, 8'hEF, 8'h76, 8'hEE);
        start_op;                      // returns at the negedge after setup
        bias = 6'd9;                   // matrix ports keep the same encodings
        for (n = 1; n <= 6; n = n + 1) compute_cycle(n);
        final_cycle;
        end_test;

        // --------------------------------------------------------------
        begin_test("Start ignored while busy (cycle 3)");
        // Operation uses G4; a second start with G1 data is pulsed during
        // cycle 3. It must be ignored: done still on the original cycle 7
        // with the G4 result.
        bias_v = 6'd11;
        set_A(8'hD8, 8'hE0, 8'hD0, 8'hE4, 8'hD8, 8'hDC, 8'hC8, 8'hE8, 8'hD8);
        set_B(8'hE0, 8'hD8, 8'hD0, 8'hD8, 8'hD4, 8'hE4, 8'hE2, 8'hE0, 8'hD8);
        set_E(8'h6A, 8'h66, 8'h6E, 8'h73, 8'h6E, 8'h6C, 8'h6E, 8'h6A, 8'h75);
        start_op;
        compute_cycle(1);
        compute_cycle(2);
        @(negedge clk);
        bias = 6'd10;
        a00 = 8'h50; a01 = 8'h58; a02 = 8'h5C; a10 = 8'h60; a11 = 8'h62;
        a12 = 8'h64; a20 = 8'h66; a21 = 8'h48; a22 = 8'h40;
        b00 = 8'h50; b01 = 8'h00; b02 = 8'h58; b10 = 8'h48; b11 = 8'h50;
        b12 = 8'h50; b20 = 8'h5C; b21 = 8'h58; b22 = 8'h4C;
        start = 1'b1;
        compute_cycle(3);              // start sampled while busy
        @(negedge clk);
        start = 1'b0;
        compute_cycle(4);
        compute_cycle(5);
        compute_cycle(6);
        final_cycle;
        end_test;

        // --------------------------------------------------------------
        begin_test("Start ignored on computation cycle 7");
        // G1 at bias 10. start = 1 (with other data) is sampled on the
        // cycle 7 edge; it must be ignored and the operation completes.
        bias_v = 6'd10;
        set_A(8'h50, 8'h58, 8'h5C, 8'h60, 8'h62, 8'h64, 8'h66, 8'h48, 8'h40);
        set_B(8'h50, 8'h00, 8'h58, 8'h48, 8'h50, 8'h50, 8'h5C, 8'h58, 8'h4C);
        set_E(8'h6B, 8'h68, 8'h64, 8'h74, 8'h70, 8'h71, 8'h68, 8'h50, 8'h6E);
        start_op;
        for (n = 1; n <= 6; n = n + 1) compute_cycle(n);
        @(negedge clk);
        scramble_ports;
        start = 1'b1;
        final_cycle;                   // start high on the cycle 7 edge
        @(negedge clk);
        start = 1'b0;
        @(posedge clk); #1;            // still complete; nothing restarted
        check_ctrl(1'b0, 1'b1, "after cycle-7 start");
        check_results("after cycle-7 start");
        check_hold(4);
        end_test;

        // --------------------------------------------------------------
        begin_test("Reset mid-computation aborts operation");
        bias_v = 6'd11;
        set_A(8'hD8, 8'hE0, 8'hD0, 8'hE4, 8'hD8, 8'hDC, 8'hC8, 8'hE8, 8'hD8);
        set_B(8'hE0, 8'hD8, 8'hD0, 8'hD8, 8'hD4, 8'hE4, 8'hE2, 8'hE0, 8'hD8);
        start_op;
        compute_cycle(1);
        compute_cycle(2);
        compute_cycle(3);
        compute_cycle(4);
        do_reset;                      // abort during cycle 5
        repeat (10) begin              // must not resume or assert done
            @(posedge clk); #1;
            check_ctrl(1'b0, 1'b0, "after abort");
            check_zero_outputs("after abort");
        end
        end_test;

        // --------------------------------------------------------------
        begin_test("Operation after abort uses cleared PEs");
        bias_v = 6'd9;
        set_A(8'h48, 8'h00, 8'h00, 8'h00, 8'h48, 8'h00, 8'h00, 8'h00, 8'h48);
        set_B(8'h4A, 8'hDC, 8'h3C, 8'h62, 8'hC6, 8'h38, 8'hD4, 8'h57, 8'h48);
        set_E(8'h4A, 8'hDC, 8'h3C, 8'h62, 8'hC6, 8'h38, 8'hD4, 8'h57, 8'h48);
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Reset after done clears outputs and done");
        do_reset;
        repeat (3) begin
            @(posedge clk); #1;
            check_ctrl(1'b0, 1'b0, "after reset");
            check_zero_outputs("after reset");
        end
        end_test;

        // --------------------------------------------------------------
        begin_test("Reset and start together after done");
        run_op;                        // same identity data, completes
        @(negedge clk);
        scramble_ports;
        reset = 1'b1; start = 1'b1;
        @(posedge clk); #1;
        check_ctrl(1'b0, 1'b0, "reset+start after done");
        check_zero_outputs("reset+start after done");
        @(negedge clk);
        reset = 1'b0; start = 1'b0;
        end_test;

        // --------------------------------------------------------------
        // Arithmetic edge cases
        // --------------------------------------------------------------
        begin_test("Zero encodings 00/80 mixed, bias 10");
        bias_v = 6'd10;
        set_A(8'h80, 8'h00, 8'h80,     // 0  0  0
              8'h50, 8'h80, 8'hD0,     // 1  0  -1
              8'h00, 8'h58, 8'h80);    // 0  2  0
        set_B(8'hD0, 8'h80, 8'h58,     // -1 0  2
              8'h80, 8'h58, 8'h00,     // 0  2  0
              8'h50, 8'h00, 8'h80);    // 1  0  0
        set_E(8'h00, 8'h00, 8'h00,     // all zero results are +0 (00)
              8'hD8, 8'h00, 8'h58,     // -2  0  2
              8'h00, 8'h60, 8'h00);    // 0   4  0
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("A all 80 (-0) times signed B -> all 00");
        set_A(8'h80, 8'h80, 8'h80, 8'h80, 8'h80, 8'h80, 8'h80, 8'h80, 8'h80);
        set_B(8'hD0, 8'h58, 8'h80, 8'h50, 8'h80, 8'hD8, 8'h80, 8'h60, 8'h48);
        set_E(8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00);
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("All-zero matrices (00 and 80)");
        set_A(8'h00, 8'h80, 8'h00, 8'h80, 8'h00, 8'h80, 8'h00, 8'h80, 8'h00);
        set_B(8'h80, 8'h00, 8'h80, 8'h00, 8'h80, 8'h00, 8'h80, 8'h00, 8'h80);
        set_E(8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00, 8'h00);
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Exact cancellation gives +0, bias 10");
        set_A(8'h50, 8'hD0, 8'h00,     // 1  -1   0
              8'h58, 8'h48, 8'hD0,     // 2  0.5 -1
              8'h5C, 8'hDC, 8'h54);    // 3  -3  1.5
        set_B(8'h50, 8'h58, 8'h5C,     // 1  2  3
              8'h50, 8'h58, 8'h5C,     // 1  2  3
              8'h00, 8'h50, 8'h50);    // 0  1  1
        set_E(8'h00, 8'h00, 8'h00,     // 1-1, 2-2, 3-3 -> 00 (not 80)
              8'h5A, 8'h60, 8'h65,     // 2.5  4    6.5
              8'h00, 8'h54, 8'h54);    // 0    1.5  1.5
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Product rounding: ties-to-even and carry");
        // 1.125*1.5   = 1.6875  -> tie, rounds up to even 1.75 (56)
        // 1.125*1.75  = 1.96875 -> rounds up, carries into exponent: 2.0 (58)
        // 1.125*1.125 = 1.265625-> rounds down to 1.25 (52)
        // 1.5*1.75    = 2.625   -> tie, rounds down to even 2.5 (5A)
        bias_v = 6'd10;
        set_A(8'h51, 8'h00, 8'h00,     // 1.125
              8'h54, 8'h00, 8'h00,     // 1.5
              8'h51, 8'h00, 8'h00);    // 1.125
        set_B(8'h54, 8'h56, 8'h51,     // 1.5  1.75  1.125
              8'h00, 8'h00, 8'h00,
              8'h00, 8'h00, 8'h00);
        set_E(8'h56, 8'h58, 8'h52,     // 1.75  2.0  1.25
              8'h59, 8'h5A, 8'h56,     // 2.25  2.5  1.75
              8'h56, 8'h58, 8'h52);
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Sum rounding: ties-to-even and carry");
        // 1     + 0.0625 = 1.0625 -> tie, stays even 1.0  (50)
        // 1.125 + 0.0625 = 1.1875 -> tie, rounds to even 1.25 (52)
        // 1.875 + 0.0625 = 1.9375 -> tie, rounds up with carry to 2.0 (58)
        set_A(8'h50, 8'h30, 8'h00,     // 1      0.0625 0
              8'h51, 8'h30, 8'h00,     // 1.125  0.0625 0
              8'h57, 8'h30, 8'h00);    // 1.875  0.0625 0
        set_B(8'h50, 8'h50, 8'h50,     // 1 1 1
              8'h50, 8'h50, 8'h00,     // 1 1 0
              8'h00, 8'h00, 8'h00);
        set_E(8'h50, 8'h50, 8'h50,
              8'h52, 8'h52, 8'h51,
              8'h58, 8'h58, 8'h57);
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Separate (non-fused) rounding");
        // c00: round(1.125*1.5)=1.75, 1.75 - 1.75 = 0 -> 00
        //      (a fused MAC would give -0.0625 = B0)
        // c10: round(1.5*1.5)=2.25, 2.25 - 1.625 = 0.625 (4A)
        // c20: 1.5 + 0.125 - 0.125 = 1.5 (54)
        set_A(8'h51, 8'hD6, 8'h00,     // 1.125 -1.75  0
              8'h54, 8'hD5, 8'h00,     // 1.5   -1.625 0
              8'h50, 8'h38, 8'hB8);    // 1     0.125  -0.125
        set_B(8'h54, 8'h00, 8'h00,     // 1.5
              8'h50, 8'h00, 8'h00,     // 1
              8'h50, 8'h00, 8'h00);    // 1
        set_E(8'h00, 8'h00, 8'h00,
              8'h4A, 8'h00, 8'h00,
              8'h54, 8'h00, 8'h00);
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Product saturation +/-, bias 12");
        // Max magnitude at bias 12 is 15 (7F/FF).
        bias_v = 6'd12;
        set_A(8'h70, 8'h00, 8'h00,     // 4
              8'hF0, 8'h00, 8'h00,     // -4
              8'h78, 8'h78, 8'h00);    // 8  8
        set_B(8'h70, 8'hF0, 8'h60,     // 4  -4  1
              8'h00, 8'h00, 8'h00,
              8'h00, 8'h00, 8'h00);
        set_E(8'h7F, 8'hFF, 8'h70,     // 16->15  -16->-15  4
              8'hFF, 8'h7F, 8'hF0,     // -15  15  -4
              8'h7F, 8'hFF, 8'h78);    // 32->15 -32->-15 8
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("Accumulator saturation and continue, bias 12");
        // c00: 8+8=16 -> 15 (7F), then 15-1 = 14 (7E): saturation is applied
        //      to the stored accumulator before the next addition.
        // c22: -15*1 + -15*-1 + 0 = 0 -> 00
        set_A(8'h78, 8'h78, 8'hE0,     // 8    8   -1
              8'h7F, 8'h00, 8'h00,     // 15   0    0
              8'hFF, 8'hFF, 8'h00);    // -15 -15   0
        set_B(8'h60, 8'h60, 8'h60,     // 1  1   1
              8'h60, 8'h7F, 8'hE0,     // 1  15 -1
              8'h60, 8'h60, 8'h60);    // 1  1   1
        set_E(8'h7E, 8'h7E, 8'hE0,
              8'h7F, 8'h7F, 8'h7F,
              8'hFF, 8'hFF, 8'h00);
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        begin_test("E=15 inputs are finite (no inf/NaN), bias 10");
        // 7F = +60, FF = -60, 78 = +32 at bias 10.
        bias_v = 6'd10;
        set_A(8'h7F, 8'h00, 8'h00,
              8'hFF, 8'h00, 8'h00,
              8'h78, 8'h00, 8'h00);
        set_B(8'h50, 8'h58, 8'hD0,     // 1  2  -1
              8'h00, 8'h00, 8'h00,
              8'h00, 8'h00, 8'h00);
        set_E(8'h7F, 8'h7F, 8'hFF,     // 60  120->sat  -60
              8'hFF, 8'hFF, 8'h7F,     // -60 -120->sat 60
              8'h78, 8'h7F, 8'hF8);    // 32  64->sat   -32
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        // Bias sweep: identical encodings at every tested bias.
        // A = [50 58 00; 48 54 D0; 60 00 40], B = [50 00 58; 58 C8 00; 00 48 50]
        // --------------------------------------------------------------
        set_A(8'h50, 8'h58, 8'h00, 8'h48, 8'h54, 8'hD0, 8'h60, 8'h00, 8'h40);
        set_B(8'h50, 8'h00, 8'h58, 8'h58, 8'hC8, 8'h00, 8'h00, 8'h48, 8'h50);

        begin_test("Bias sweep: bias 9");
        bias_v = 6'd9;
        set_E(8'h6A, 8'hD8, 8'h60, 8'h66, 8'hDA, 8'h00, 8'h68, 8'h40, 8'h70);
        check_model;
        run_op;
        end_test;

        begin_test("Bias sweep: bias 10");
        bias_v = 6'd10;
        set_E(8'h62, 8'hD0, 8'h58, 8'h5E, 8'hD2, 8'h00, 8'h60, 8'h38, 8'h68);
        check_model;
        run_op;
        end_test;

        begin_test("Bias sweep: bias 11");
        bias_v = 6'd11;
        set_E(8'h5A, 8'hC8, 8'h50, 8'h56, 8'hCA, 8'h00, 8'h58, 8'h30, 8'h60);
        check_model;
        run_op;
        end_test;

        begin_test("Bias sweep: bias 12");
        bias_v = 6'd12;
        set_E(8'h52, 8'hC0, 8'h48, 8'h4E, 8'hC2, 8'h00, 8'h50, 8'h28, 8'h58);
        check_model;
        run_op;
        end_test;

        // --------------------------------------------------------------
        // Randomized regression vs. reference model, inputs scrambled
        // during every computation, back-to-back operations.
        // --------------------------------------------------------------
        begin_test("Random regression, bias 9..12 (4 x 40 ops)");
        scramble = 1'b1;
        for (b_i = 9; b_i <= 12; b_i = b_i + 1) begin
            for (k = 0; k < 40; k = k + 1) begin
                bias_v = b_i;
                for (i = 0; i < 9; i = i + 1) begin
                    A_v[i] = rand_cf8(bias_v);
                    B_v[i] = rand_cf8(bias_v);
                end
                model_matmul;
                if (!model_uf) begin
                    for (i = 0; i < 9; i = i + 1) exp_v[i] = mdl_v[i];
                    run_op;
                    random_ops = random_ops + 1;
                end
            end
        end
        scramble = 1'b0;
        $display("     %0d random operations checked", random_ops);
        end_test;

        // --------------------------------------------------------------
        // Summary
        // --------------------------------------------------------------
        repeat (2) @(posedge clk);
        $display("==============================================");
        if (tb_errors != 0)
            $display("NOTE: TB reference model disagreed with %0d hand values", tb_errors);
        if (errors == 0)
            $display("ALL %0d TESTS PASSED", test_num);
        else
            $display("%0d of %0d TESTS FAILED, %0d total mismatches",
                     tests_failed, test_num, errors);
        $display("==============================================");
        $finish;
    end

endmodule
