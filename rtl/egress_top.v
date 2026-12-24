module egress_top #(
	parameter WIDTH      = 16,
	parameter CLASSES    = 8,
	parameter DEPTH      = 8,
	parameter LSB_HIGH   = 1,
    parameter NUM_STRICT = 6,
    parameter QUANTUM    = 2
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
    
    generate 
        if (NUM_STRICT == 0) begin : gen_drr_only
            drr_picker #(
                .QUANTUM(QUANTUM),
                .DRR_CLASSES(CLASSES)
            ) drr (
                .clk(clk), .rst_n(rst_n),
                .take(out_ready), 
                .nonempty(class_nonempty),
                .pick(picked)
            );
        end
        else if (NUM_STRICT == CLASSES) begin : gen_strict_only
            priority_picker #(
                .CLASSES(CLASSES),
                .LSB_HIGH(LSB_HIGH)
            ) pick (
                .in(class_nonempty),
                .class_pop(picked)
            );
        end
        else begin : gen_hybrid
            localparam DRR_CLASSES = CLASSES - NUM_STRICT;

            wire [NUM_STRICT-1:0] strict_nonempty = class_nonempty[NUM_STRICT-1:0];
            wire [DRR_CLASSES-1:0] drr_nonempty   = class_nonempty[CLASSES-1:NUM_STRICT];
            wire [NUM_STRICT-1:0] strict_pick;
            wire [DRR_CLASSES-1:0] drr_pick;
            wire                   strict_any = |strict_nonempty;

            priority_picker #(
                .CLASSES(NUM_STRICT),
                .LSB_HIGH(LSB_HIGH)
            ) pick (
                .in(strict_nonempty),
                .class_pop(strict_pick)
            );

            drr_picker #(
                .QUANTUM(QUANTUM),
                .DRR_CLASSES(DRR_CLASSES)
            ) drr (
                .clk(clk), .rst_n(rst_n),
                .take(out_ready && !strict_any),
                .nonempty(drr_nonempty),
                .pick(drr_pick)
            );

            assign picked = strict_any ? {{DRR_CLASSES{1'b0}}, strict_pick} : {drr_pick, {NUM_STRICT{1'b0}}};
        end
    endgenerate

	assign class_pop = {CLASSES{out_ready}} & picked;
    assign out_valid = |class_pop;
endmodule
