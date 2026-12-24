module drr_picker #(
    parameter DRR_CLASSES = 6,
    parameter QUANTUM     = 2
) (
    input                    clk,
    input                    rst_n,
    input                    take,
    input  [DRR_CLASSES-1:0] nonempty,
    output [DRR_CLASSES-1:0] pick
);
    localparam CW  = (DRR_CLASSES > 1) ? $clog2(DRR_CLASSES) : 1;
    localparam CRW = $clog2(QUANTUM+1);
    localparam [CRW-1:0] Q_INIT = QUANTUM;
    localparam [CRW-1:0] ONE    = 1;

    reg [CW-1:0]          curr;
    reg [CRW:0]           credit;
    reg [CW-1:0]          next_curr;
    reg                   stay;
    reg [DRR_CLASSES-1:0] pick_r;

    integer k;
    integer idx;

    assign pick = pick_r;

    always @(*) begin
        pick_r    = {DRR_CLASSES{1'b0}};
        next_curr = curr;
        stay      = 1'b0;
	idx       = 0;

        if (nonempty[curr] && (credit != {CRW{1'b0}})) begin
            stay         = 1'b1;
            next_curr    = curr;
            pick_r[curr] = 1'b1;
        end
        else if (|nonempty) begin
            for (k = DRR_CLASSES; k >= 1; k = k - 1) begin
                idx = curr + k;
                if (idx >= DRR_CLASSES) begin
                    idx = idx - DRR_CLASSES;
                end
                if (nonempty[idx]) begin
                    next_curr = idx[CW-1:0];
                end
            end
            pick_r[next_curr] = 1'b1;
        end
    end
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            credit <= Q_INIT;
            curr   <= {CW{1'b0}};
        end
        else if (take && (|nonempty)) begin
            if (stay) begin
                credit <= credit - ONE;
            end
            else begin
                curr   <= next_curr;
                credit <= (Q_INIT - 1'b1);
            end
        end
    end
endmodule
