/*
 * Copyright (c) 2026 Toivo Henningsson
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

`include "common_pl.vh"

/*
bits[1:0]: (x,   y) current square [bottom_left, top_right]
bits[3:2]: (x-1, y)
bits[5:4]: (x,   y-1)
bits[7:6]: (x-1, y-1)

color_index = 0: transparent
              1: right side
              2: bottom side
              3: top side
*/
module logo_color_picker(
		input wire [7:0] bits,
		input wire triangle,

		output logic [1:0] color_index
	);
	always_comb begin
		color_index = '0;
		if (triangle == 0) begin
			if (bits[6]) color_index = 1;
			if (bits[5]) color_index = 2;
			if (bits[0]) color_index = 3;
		end else begin
			if (bits[7]) color_index = 2;
			if (bits[2]) color_index = 1;
			if (bits[1]) color_index = 3;
		end
	end
endmodule : logo_color_picker

module logo_renderer #(
		parameter X_BITS = 10, Y_BITS = 9, FRAC_BITS = 4, LOGO_X_BITS = 6, LOGO_Y_BITS = 5,
		COLOR_BITS = 2
	) (
		input wire clk, reset,

		input wire new_line,
		input wire [X_BITS-1:0] x_initial,

		input wire [Y_BITS-1:0] y,

		input wire [1:0] consume_pixel,
		output wire [COLOR_BITS-1:0] color_index
	);

	reg [X_BITS-1:0] x;
	reg [5:0] curr_line_bits, prev_line_bits;

	wire [FRAC_BITS-1:0] x_frac = x[FRAC_BITS-1:0];
	wire [FRAC_BITS-1:0] y_frac = y[FRAC_BITS-1:0];

	//wire read_prev_line = x[0];
	wire read_prev_line = x[1];

	wire [LOGO_X_BITS-1:0] x_table = x[LOGO_X_BITS+FRAC_BITS-1 -: LOGO_X_BITS];
	wire [LOGO_Y_BITS-1:0] y_table = y[LOGO_Y_BITS+FRAC_BITS-1 -: LOGO_Y_BITS] - read_prev_line;

	wire [1:0] read_bits;
	logo_table logo_table_inst(
		.addr({x_table, y_table}),
		.data(read_bits)
	);

	always_ff @(posedge clk) begin
		if (reset || new_line) begin
			x <= x_initial;
			curr_line_bits <= '0;
			prev_line_bits <= '0;
		end else begin
			x <= x + consume_pixel;

//			if (x_frac == '1 && consume_pixel) begin
			if (x_frac[FRAC_BITS-1:1] == '1 && (x_frac[0] == 1 || consume_pixel[1])) begin
				curr_line_bits[5:2] <= curr_line_bits[3:0];
				prev_line_bits[5:2] <= prev_line_bits[3:0];
			end

			if (read_prev_line) prev_line_bits[1:0] <= read_bits;
			else curr_line_bits[1:0] <= read_bits;
		end
	end

	wire triangle = (y_frac >= x_frac);

	logo_color_picker picker(
		.bits({prev_line_bits[5:2], curr_line_bits[5:2]}),
		.triangle(triangle),
		.color_index(color_index)
	);
endmodule
