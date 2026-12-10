module switch_top #(
	parameter N     = 4,
	parameter WIDTH = 16,
	parameter DEPTH = 8
) (
	input                      clk,
	input                      rst_n,
	input  [N-1:0]             in_valid,
	input  [N*$clog2(N)-1:0]   in_dst,
	input  [N*WIDTH-1:0]       in_data,
	output [N-1:0]             overflow,
	output [N-1:0]             out_valid,
	output [N*WIDTH-1:0]       out_data
);
	localparam AW = $clog2(N);

	wire [N*N-1:0]     req;
	wire [N*N-1:0]     match;
	wire [N*WIDTH-1:0] deq_data;

	genvar i;
	generate
		for (i = 0; i < N; i = i + 1) begin : g_in
			voq_stage #(
				.N     (N),
				.WIDTH (WIDTH),
				.DEPTH (DEPTH)
			) u_voq (
				.clk      (clk),
				.rst_n    (rst_n),
				.in_valid (in_valid[i]),
				.in_dst   (in_dst[i*AW +: AW]),
				.in_data  (in_data[i*WIDTH +: WIDTH]),
				.deq      (match[i*N +: N]),
				.req      (req[i*N +: N]),
				.deq_data (deq_data[i*WIDTH +: WIDTH]),
				.overflow (overflow[i])
			);
		end
	endgenerate

	islip_sched #(
		.N (N)
	) u_sched (
		.clk   (clk),
		.rst_n (rst_n),
		.req   (req),
		.match (match)
	);

	crossbar #(
		.N     (N),
		.WIDTH (WIDTH)
	) u_xbar (
		.match     (match),
		.in_data   (deq_data),
		.out_data  (out_data),
		.out_valid (out_valid)
	);
endmodule
