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
    output [WIDTH-1:0] out_data,
	input  [WIDTH-1:0] in_data,
	input              in_valid,
	input              out_ready,
	input              clk,
	input              rst_n
);
	wire [CLASSES-1:0] class_nonempty, class_pop, picked;
    reg                out_valid_r;
    reg  [WIDTH-1:0]   out_data_r;
    wire               can_load;
    wire [WIDTH-1:0]   head_data;
 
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
                .take(can_load), 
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
                .take(can_load && !strict_any),
                .nonempty(drr_nonempty),
                .pick(drr_pick)
            );

            assign picked = strict_any ? {{DRR_CLASSES{1'b0}}, strict_pick} : {drr_pick, {NUM_STRICT{1'b0}}};
        end
    endgenerate

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid_r <= 1'b0;
        end
        else if (can_load) begin
            out_valid_r <= |class_pop;
        end
    end

    always @(posedge clk) begin
        out_data_r <= head_data | ({WIDTH{!can_load}} & out_data_r);
    end

	assign class_pop = {CLASSES{can_load}} & picked;
    assign out_valid = out_valid_r;
    assign can_load  = !out_valid_r || out_ready;
    assign out_data  = out_data_r;
endmodule
