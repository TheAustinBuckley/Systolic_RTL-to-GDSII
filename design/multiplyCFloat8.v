// Tesla CFloat8 E4M3 multiplier for ECE460M Lab 6.
//
// Interface: a and b are encoded operands; bias is the shared, unsigned
// 6-bit exponent bias captured by Matrix at setup. result is the rounded,
// saturated 8-bit product. No clock, reset, enable, or internal state is used.
// Allow the combinational path to settle before sampling result.
//
// Encoding: [7] sign, [6:3] exponent E, [2:0] fraction F.
// A normal value is (-1)^sign * (1 + F/8) * 2^(E-bias).
// 00 and 80 are accepted as zero. E=15 is finite: there are no infinities
// or NaNs. Overflow clamps to 7F (positive) or FF (negative).
// Rounding is nearest, ties-to-even, applied to magnitude for either sign.
//
//
// The product is rounded/saturated BEFORE addition, as the lab requires.
// Operand forwarding registers belong in the PE, not in this module.
module multiplyCFloat8 (
    input  wire [7:0] a, b,
    input  wire [5:0] bias,
    output reg  [7:0] result
);
    wire sign_result = a[7] ^ b[7];
    wire zero_a = (a[6:3] == 4'd0);
    wire zero_b = (b[6:3] == 4'd0);

    // Restore each implicit leading 1. These integers represent significands
    // multiplied by 8, so their full 8-bit product is scaled by 64.
    wire [7:0] full_product = {1'b1, a[2:0]} * {1'b1, b[2:0]};

    // The product is in [1,4). Bit 7 means it is >=2 and needs one right
    // normalization shift, compensated by increasing its exponent by one.
    // Explicit signed extensions preserve negative intermediate exponents.
    wire signed [6:0] normal_exp =
        $signed({3'b000, a[6:3]}) + $signed({3'b000, b[6:3]})
        - $signed({1'b0, bias}) + (full_product[7] ? 7'sd1 : 7'sd0);
    wire [2:0] fraction = full_product[7] ? full_product[6:4]
                                                       : full_product[5:3];

    // Guard is the first discarded bit. Sticky records whether any remaining
    // discarded bit is 1. At a tie (guard=1, sticky=0), round up only if the
    // retained fraction is odd, making the final retained value even.
    wire guard_bit = full_product[7] ? full_product[3] : full_product[2];
    wire sticky_bit = full_product[7] ? (|full_product[2:0])
                                                        : (|full_product[1:0]);
    wire round_up = guard_bit && (sticky_bit || fraction[0]);
    wire [3:0] rounded_fraction = {1'b0, fraction} + {3'b000, round_up};

    // Rounding 1.111 upward gives 10.000: the packed fraction becomes 000
    // and the exponent increases. Check overflow AFTER this adjustment.
    wire signed [6:0] rounded_exp = normal_exp
                                  + (rounded_fraction[3] ? 7'sd1 : 7'sd0);

    // Every branch assigns result: output reg here is combinational storage
    // syntax, not a flip-flop. Both zero signs yield canonical positive zero.
    always @* begin
        if (zero_a || zero_b || normal_exp < 7'sd1)
            result = 8'h00;
        else if (rounded_exp > 7'sd15)
            result = {sign_result, 7'h7f};
        else
            result = {sign_result, rounded_exp[3:0], rounded_fraction[2:0]};
    end
endmodule
