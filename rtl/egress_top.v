module egress_top #(
	parameter WIDTH    = 16,
	parameter CLASSES  = 8,
	parameter DEPTH    = 8,
	parameter LSB_HIGH = 1
)(
	output             drop,
    output             out_valid,
	output [WIDTH-1:0] head_data,
	input  [WIDTH-1:0] in_data,
	input              in_valid,
	input              out_ready,
	input              clk,
	input              rst_n
);
	wire [CLASSES-1:0] class_nonempty, class_pop, picked;
 
	egress_queues #(
		.CLASSES(CLASSES),
		.WIDTH(WIDTH),
		.DEPTH(DEPTH)
	) ques (
		.clk(clk), .rst_n(rst_n),
		.drop(drop), .head_data(head_data),
		.in_data(in_data), .in_valid(in_valid),
		.class_nonempty(class_nonempty),
		.class_pop(class_pop)
	);

	priority_picker #(
		.CLASSES(CLASSES),
		.LSB_HIGH(LSB_HIGH)
	) pick (
		.in(class_nonempty),
		.class_pop(picked)
	);
	assign class_pop = {CLASSES{out_ready}} & picked;
    assign out_valid = |class_nonempty;
endmodule
