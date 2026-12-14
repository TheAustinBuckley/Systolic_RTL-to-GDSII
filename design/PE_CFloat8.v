// Registered Tesla CFloat8 multiply-and-accumulate processing element.
// Same interface as PE; instantiate PE_CFloat8 to use the modular datapath.
//
// Ports:
//   clk/reset : rising-edge clock and synchronous, active-high reset.
//   bias      : shared 6-bit exponent bias latched by Matrix during setup.
//   a/b       : 8-bit operands arriving from the left / above.
//   aout/bout : unchanged operand encodings, registered toward right / below.
//   acc       : local 8-bit running dot product; it does not move to neighbors.
//
// Each non-reset rising edge performs:
//   product  = round_and_saturate_CFloat8(a * b)
//   acc_next = round_and_saturate_CFloat8(acc + product)
//   {aout, bout, acc} <- {a, b, acc_next}
// The product and sum round SEPARATELY (nearest, ties-to-even). Overflow
// saturates to 7F / FF; exact zero becomes 00. This is not a fused MAC.
// Both arithmetic modules are combinational, so one complete MAC finishes
// per clock edge without an extra product pipeline stage.
//
// Array integration:
// - Connect bias to the operation's saved bias; keep it stable until reset
//   for the next operation. The accumulator uses this same encoding bias.
// - Assert reset for system reset AND the accepted-start setup cycle.
// - Present the three valid pairs in the lab's staggered k=0,1,2 order.
// - Supply 00 padding in unused slots and while idle. There is no enable,
//   start, done, or internal three-product counter: Matrix schedules these.
// - Zero products preserve acc, so padding flushes the registered operand
//   paths without losing the completed result. Either zero sign is accepted;
//   forwarding still preserves the original operand byte, including 80.
// - Matrix controls when the nine accumulator values become visible at its
//   outputs. This PE's acc exposes partial sums during computation.
//
// denormal arithmetic is not implemented.
// Compile this file together with multiplyCFloat8.v and addCFloat8.v.
module PE_CFloat8 (
    input  wire       clk, reset,
    input  wire [5:0] bias,
    input  wire [7:0] a, b,
    output reg  [7:0] aout, bout, acc
);
    // This 8-bit boundary enforces product rounding and saturation BEFORE
    // the adder sees it, including when a later addition would cancel it.
    wire [7:0] product;
    wire [7:0] next_acc;

    multiplyCFloat8 multiplier (
        .a(a),
        .b(b),
        .bias(bias),
        .result(product)
    );

    // No adder bias port is needed: both operands have the same bias, which
    // cancels when their exponents are compared for significand alignment.
    addCFloat8 adder (
        .a(acc),
        .b(product),
        .result(next_acc)
    );

    // These are the PE's only registers. Nonblocking assignments ensure all
    // PEs sample their old neighbor outputs on the same edge: operands advance
    // exactly one cell per clock, and the adder uses the previous acc value.
    always @(posedge clk) begin
        if (reset) begin
            aout <= 8'h00;
            bout <= 8'h00;
            acc  <= 8'h00;
        end else begin
            aout <= a;
            bout <= b;
            acc  <= next_acc;
        end
    end
endmodule
