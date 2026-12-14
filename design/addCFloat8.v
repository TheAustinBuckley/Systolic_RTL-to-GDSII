// Tesla CFloat8 E4M3 adder for ECE460M Lab 6.
//
// Interface: a and b are encoded operands using the SAME exponent bias;
// result is their rounded, saturated 8-bit sum. No clock/reset or state.
// There is no bias port: exponent alignment uses E_a-E_b, so the common
// bias cancels. The packed output retains the same bias as the inputs.
// This works for every shared lab bias (9..12); do not mix operand biases.
//
// Encoding: [7] sign, [6:3] exponent E, [2:0] fraction F.
// Normal value = (-1)^sign * (1 + F/8) * 2^(E-bias).
// 00 and 80 are zero; E=15 is finite, with no infinity or NaN encodings.
// Round magnitude to nearest, ties-to-even; saturate overflow to 7F or FF.
// Exact cancellation and all zero results are encoded as positive zero 00.
//
// The lab excludes denormals and nonzero underflow results. As a defined
// fallback outside that scope, E=0 inputs are treated as zero and exact
// results below the smallest normal magnitude are flushed to +0.
//
// In a PE, connect a to the accumulator register and b to multiplyCFloat8's
// already-rounded result. Register this adder's result on the rising edge.
// Keep the multiply and add rounding stages separate (not fused). Forward
// the original A/B bytes through separate PE registers for adjacent PEs.
module addCFloat8 (
    input  wire [7:0] a, b,
    output reg  [7:0] result
);
    wire zero_a = (a[6:3] == 4'd0);
    wire zero_b = (b[6:3] == 4'd0);

    // For normal values, comparing {exponent,fraction} compares magnitude.
    // Choose the larger magnitude first, simplifying subtraction and sign.
    wire a_larger = (a[6:0] >= b[6:0]);
    wire [7:0] large_value = a_larger ? a : b;
    wire [7:0] small_value = a_larger ? b : a;
    wire [3:0] exp_difference = large_value[6:3] - small_value[6:3];

    // Bit 18 is the implicit leading 1; [17:15] are fraction bits.
    // Fifteen trailing zeros retain all information for any 4-bit exponent
    // difference, so alignment does not discard significant operand bits.
    wire [18:0] large_sig = {1'b1, large_value[2:0], 15'b0};
    wire [18:0] small_sig = {1'b1, small_value[2:0], 15'b0} >> exp_difference;
    wire [19:0] magnitude = (a[7] == b[7])
                            ? ({1'b0, large_sig} + {1'b0, small_sig})
                            : ({1'b0, large_sig} - {1'b0, small_sig});

    reg [19:0] normalized;
    reg signed [6:0] normal_exp;
    reg signed [6:0] rounded_exp;
    reg dropped_bit;
    reg round_up;
    reg [3:0] rounded_fraction;
    integer i;

    always @* begin
        // Assign defaults on every evaluation: no latches are inferred.
        result = 8'h00;
        normalized = magnitude;
        normal_exp = $signed({3'b000, large_value[6:3]});
        rounded_exp = normal_exp;
        dropped_bit = 1'b0;
        round_up = 1'b0;
        rounded_fraction = 4'd0;

        // Zero bypasses are essential: a zero encoding has no hidden 1.
        if (zero_a && zero_b)
            result = 8'h00;
        else if (zero_a)
            result = b;
        else if (zero_b)
            result = a;
        else if (magnitude == 20'd0)
            result = 8'h00;
        else begin
            // Same-sign addition can carry into bit 19. Shift right once
            // and retain the dropped bit for the final sticky-bit decision.
            if (magnitude[19]) begin
                normalized = magnitude >> 1;
                dropped_bit = magnitude[0];
                normal_exp = normal_exp + 7'sd1;
            end else begin
                // Opposite-sign cancellation may leave leading zeros.
                // Restore the hidden 1 at bit 18 and lower the exponent.
                // This fixed-bound loop describes combinational hardware,
                // not eighteen clock cycles or a matrix-multiplication loop.
                for (i = 0; i < 18; i = i + 1) begin
                    if (!normalized[18]) begin
                        normalized = normalized << 1;
                        normal_exp = normal_exp - 7'sd1;
                    end
                end
            end

            // Keep [17:15]. Guard bit 14 plus lower/sticky bits distinguishes
            // below half, exactly half, and above half. Retained bit 15
            // decides whether an exact tie rounds upward to an even value.
            round_up = normalized[14]
                       && ((|normalized[13:0]) || dropped_bit || normalized[15]);
            rounded_fraction = {1'b0, normalized[17:15]} + {3'b000, round_up};
            rounded_exp = normal_exp + (rounded_fraction[3] ? 7'sd1 : 7'sd0);

            // Rounding can itself overflow the fraction or maximum exponent.
            // The larger operand's sign is also the nonzero result's sign.
            if (normal_exp < 7'sd1)
                result = 8'h00;
            else if (rounded_exp > 7'sd15)
                result = {large_value[7], 7'h7f};
            else
                result = {large_value[7], rounded_exp[3:0], rounded_fraction[2:0]};
        end
    end
endmodule
