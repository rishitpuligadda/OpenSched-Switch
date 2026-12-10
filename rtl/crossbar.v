module crossbar #(
	parameter N     = 4,
	parameter WIDTH = 16
) (
	input  [N*N-1:0]     match,
	input  [N*WIDTH-1:0] in_data,
	output reg [N*WIDTH-1:0] out_data,
	output reg [N-1:0]       out_valid
);
	integer         i;
	integer         j;
	reg [WIDTH-1:0] acc;
	reg             vld;

	always @(*) begin
		out_data  = {N*WIDTH{1'b0}};
		out_valid = {N{1'b0}};
		for (j = 0; j < N; j = j + 1) begin
			acc = {WIDTH{1'b0}};
			vld = 1'b0;
			for (i = 0; i < N; i = i + 1) begin
				if (match[i*N + j]) begin
					acc = acc | in_data[i*WIDTH +: WIDTH];
					vld = 1'b1;
				end
			end
			out_data[j*WIDTH +: WIDTH] = acc;
			out_valid[j]               = vld;
		end
	end
endmodule
