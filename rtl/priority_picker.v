module priority_picker # (
	parameter CLASSES  = 8,
	parameter LSB_HIGH = 0
) (
	output reg [CLASSES-1:0] class_pop,
	input      [CLASSES-1:0] in
);
	localparam [CLASSES-1:0] ONE = {{(CLASSES-1){1'b0}}, 1'b1};
	generate
		if (LSB_HIGH) begin : g_lsb
			integer i;
			always @(*) begin
				class_pop = {CLASSES{1'b0}};
				for (i = CLASSES - 1; i >= 0; i = i - 1) begin
					if (in[i]) begin
						class_pop = (ONE << i);
					end
				end
			end
		end
		else begin : g_msb
			integer i;
			always @(*) begin
				class_pop = {CLASSES{1'b0}};
				for (i = 0; i < CLASSES; i = i + 1) begin
					if (in[i]) begin
						class_pop = (ONE << i);
					end
				end
			end
		end
	endgenerate
endmodule
