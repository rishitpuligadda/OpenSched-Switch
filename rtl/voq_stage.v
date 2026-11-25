module voq_stage #(
    parameter N     = 4,
    parameter WIDTH = 16,
    parameter DEPTH = 8
) (
    input                      clk,
    input                      rst_n,
    input                      in_valid,
    input  [$clog2(N)-1:0]     in_dst,
    input  [WIDTH-1:0]         in_data,
    input  [N-1:0]             deq,
    output [N-1:0]             req,
    output reg [WIDTH-1:0]     deq_data,
    output                     overflow
);
	wire [N-1:0]       fifo_empty;
	wire [N-1:0]       fifo_overflow;
	wire [N*WIDTH-1:0] fifo_head;
	integer            k;

	genvar i;
	generate
		for (i = 0; i < N; i = i + 1) begin : g_voq
			wire fifo_wr_en;
			assign fifo_wr_en = in_valid && (in_dst == i);

			sync_fifo #(
				.WIDTH (WIDTH),
				.DEPTH (DEPTH)
			) u_fifo (
				.clk      (clk),
				.rst_n    (rst_n),
				.wr_en    (fifo_wr_en),
				.wr_data  (in_data),
				.rd_en    (deq[i]),
				.full     (),
				.empty    (fifo_empty[i]),
				.rd_data  (fifo_head[i*WIDTH +: WIDTH]),
				.count    (),
				.overflow (fifo_overflow[i])
			);
		end
	endgenerate

	assign req      = ~fifo_empty;
	assign overflow = |fifo_overflow;

	always @(*) begin
		deq_data = {WIDTH{1'b0}};
		for (k = 0; k < N; k = k + 1) begin
			if (deq[k]) begin
				deq_data = deq_data | fifo_head[k*WIDTH +: WIDTH];
			end
		end
	end
endmodule
