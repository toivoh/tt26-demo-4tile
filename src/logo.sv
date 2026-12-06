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
		input wire en_3d,

		output logic [1:0] color_index
	);
	always_comb begin
		color_index = '0;
		if (triangle == 0) begin
			if (en_3d) begin
				if (bits[6]) color_index = 1;
				if (bits[5]) color_index = 2;
			end
			if (bits[0]) color_index = 3;
		end else begin
			if (en_3d) begin
				if (bits[7]) color_index = 2;
				if (bits[2]) color_index = 1;
			end
			if (bits[1]) color_index = 3;
		end
	end
endmodule : logo_color_picker

module logo_renderer #(
		parameter X_BITS = 10, Y_BITS = 9, FRAC_BITS = 4, LOGO_X_BITS = 6, LOGO_Y_BITS = 5,
		COLOR_BITS = 2
	) (
		input wire clk, reset,

`ifdef USE_TWO_LOGOS
		input wire logo_sel,
`endif
		input wire en_3d,

		input wire new_line,
		input wire [X_BITS-1:0] x_initial,

		input wire [Y_BITS-1:0] y,

		input wire [1:0] consume_pixel,
		output wire [COLOR_BITS-1:0] color_index
	);

`ifndef USE_TWO_LOGOS
	wire logo_sel = 0;
`endif

	reg [X_BITS-1:0] x;
	reg [5:0] curr_line_bits, prev_line_bits;

	wire [FRAC_BITS-1:0] x_frac = x[FRAC_BITS-1:0];
	wire [FRAC_BITS-1:0] y_frac = y[FRAC_BITS-1:0];

	//wire read_prev_line = x[0];
	wire read_prev_line = x[1];

	wire [LOGO_X_BITS-1:0] x_table = x[LOGO_X_BITS+FRAC_BITS-1 -: LOGO_X_BITS];
	wire [LOGO_Y_BITS-1:0] y_table = y[LOGO_Y_BITS+FRAC_BITS-1 -: LOGO_Y_BITS] - read_prev_line;

`ifdef USE_LOGO_PIPE
	reg read_prev_line_delay1, read_prev_line_delay2;
	reg [LOGO_Y_BITS-1:0] y_table_delayed;
	always_ff @(posedge clk) begin
		read_prev_line_delay2 <= read_prev_line_delay1;
		read_prev_line_delay1 <= read_prev_line;
		y_table_delayed <= y_table;
	end
`else
	wire read_prev_line_delay1 = read_prev_line;
	wire read_prev_line_delay2 = read_prev_line;
	wire [LOGO_Y_BITS-1:0] y_table_delayed = y_table;
`endif


	wire [1:0] read_bits_logo;
	wire [1:0] read_bits_presents;
	logo_table logo_table_inst(
		.addr({x_table, y_table_delayed}),
		.data(read_bits_logo)
	);
`ifdef USE_TWO_LOGOS
	presents_table presents_table_inst(
		.addr({x_table, y_table_delayed}),
		.data(read_bits_presents)
	);
//	wire [1:0] read_bits_d1 = logo_sel ? read_bits_presents : read_bits_logo;
`else
//	wire [1:0] read_bits_d1 = read_bits_logo;
	assign read_bits_presents = read_bits_logo;
`endif

`ifdef USE_LOGO_PIPE
	reg [1:0] read_bits_l_d2;
	reg [1:0] read_bits_p_d2;
	always_ff @(posedge clk) begin
		read_bits_l_d2 <= read_bits_logo;
		read_bits_p_d2 <= read_bits_presents;
	end
	wire [1:0] read_bits_d2 = logo_sel ? read_bits_p_d2 : read_bits_l_d2;
`else
	wire [1:0] read_bits_d2 = logo_sel ? read_bits_presents : read_bits_logo;
`endif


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

			if (read_prev_line_delay2) prev_line_bits[1:0] <= read_bits_d2;
			else curr_line_bits[1:0] <= read_bits_d2;
		end
	end

	wire triangle = (y_frac >= x_frac);

	logo_color_picker picker(
		.bits({prev_line_bits[5:2], curr_line_bits[5:2]}),
		.triangle(triangle), .en_3d(en_3d),
		.color_index(color_index)
	);
endmodule
