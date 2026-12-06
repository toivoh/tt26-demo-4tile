/*
 * Copyright (c) 2026 Toivo Henningsson
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module mult_accumulator #(
		parameter ACC_BITS=7,
		FRAC_BITS=8, // frac bits become the LSBs for the result
		// Don't change
		TERM_BITS = ACC_BITS
	) (
		input wire clk, reset,

		input wire reset_acc, reset_sreg,
		input wire [ACC_BITS-1:0] acc_initial,
		input wire [FRAC_BITS-1:0] sreg_initial,

		input wire term_mask_by_factor_en, term_mask_en,
		input wire en,
		input wire invert_sreg,
		input wire [TERM_BITS-1:0] term,

		output wire [ACC_BITS+FRAC_BITS-1:0] result
	);

	reg [ACC_BITS-1:0] acc;
	reg [FRAC_BITS-1:0] sreg;

/*
	wire [TERM_BITS-1:0] term0 = acc >> 1;
	wire [TERM_BITS-1:0] term1 = (term_mask_by_factor_en && sreg[0] == 0) ? 0 : term;
	wire [ACC_BITS-1:0] sum = term0 + term1;
	wire [ACC_BITS-1:0] next_acc = sum;
*/
	wire [TERM_BITS-1:0] term0 = acc;
	wire [TERM_BITS-1:0] term1 = ((term_mask_by_factor_en && sreg[0] == 0) || term_mask_en) ? 0 : term;
	wire [ACC_BITS+1-1:0] sum = term0 + term1;
	wire [ACC_BITS-1:0] next_acc = sum >> 1;

	always_ff @(posedge clk) begin
		if (reset || reset_acc) begin
			acc <= acc_initial;
		end else if (en) begin
			acc <= next_acc;
		end
		if (reset || reset_sreg) begin
			sreg <= sreg_initial;
		end else if (en) begin
			sreg <= {sum[0] ^ invert_sreg, sreg[FRAC_BITS-1:1]};
		end
	end

	assign result = {acc, sreg};
endmodule : mult_accumulator

/*
To evalute for a given x:
- Keep x constant for the whole time, from the first reset cycle to whenever the result is used
- Reset for at least one cycle
- Go through all values of {t_top, t} in order, with en=1 for one cycle for each value
Then, the result is valid.
*/
module poly_evaluator #(
		parameter TERM_BITS = 6, FRAC_BITS = 10, T_BITS = 4, MODE_BITS = 2
	) (
		input wire clk, reset, en,
		input wire [T_BITS-1:0] t,
		input wire t_top,

		input wire [MODE_BITS-1:0] mode,
		input wire [TERM_BITS-1:0] x,

		output wire [FRAC_BITS+1-1:0] result
	);
	wire mode_0or3 = (mode[0] == mode[1]);

	wire [TERM_BITS-1:0] xx = mode[0] ? x : ~x;

	wire [TERM_BITS+1-1:0] factor2 = (xx << 1) ^ (1 << TERM_BITS);
	wire [TERM_BITS+1-1:0] factor2_abs = factor2[TERM_BITS] ? ~factor2 : factor2;

//	wire [FRAC_BITS-1:0] sreg_initial = {xx, {(FRAC_BITS-TERM_BITS){1'b0}}};
//	wire [FRAC_BITS-1:0] sreg_initial = mode[0] ? '1 : {factor2_abs, {(FRAC_BITS-TERM_BITS){1'b0}}};
//	wire [FRAC_BITS-1:0] sreg_initial = mode[0] ? '1 : (mode[1] ? {x >> 1, {(FRAC_BITS-TERM_BITS){1'b0}}} : {factor2_abs, {(FRAC_BITS-TERM_BITS){1'b0}}});
	logic [FRAC_BITS-1:0] sreg_initial;
	always_comb begin
		sreg_initial = '0;
		if (mode_0or3) sreg_initial = {factor2_abs, {(FRAC_BITS-TERM_BITS){1'b0}}};
//		else if (mode[1]) sreg_initial = {x >> 1, {(FRAC_BITS-TERM_BITS){1'b0}}}; // mode == 2
		else if (mode[1]) sreg_initial = {1'b0, x, {(FRAC_BITS-1-TERM_BITS){1'b0}}}; // mode == 2, better precision
		else sreg_initial = '1; // mode == 1
	end

	wire reset_acc = reset || (t == '1 && en);
	wire en_eff = en && (t <= TERM_BITS + FRAC_BITS);
	wire term_mask_en = t >= FRAC_BITS;

	wire invert_sreg = t_top && (factor2[TERM_BITS] || !mode_0or3);

	wire [FRAC_BITS-1:0] result0;
	mult_accumulator #(.ACC_BITS(TERM_BITS), .FRAC_BITS(FRAC_BITS)) mult(
		.clk(clk), .reset(reset),

		.reset_acc(reset_acc),
		.reset_sreg(reset),
		.acc_initial('0),
		.sreg_initial(sreg_initial),

		.term_mask_by_factor_en(1), .term_mask_en(term_mask_en), .invert_sreg(invert_sreg),
		.en(en_eff),
		.term(xx),

		.result(result0)
	);
	assign result = {!mode_0or3 || factor2[TERM_BITS], result0};
endmodule : poly_evaluator
