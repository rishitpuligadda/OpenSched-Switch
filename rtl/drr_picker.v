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
    localparam CRW = $clog2(QUANTUM+1);
    localparam [CRW-1:0] Q_INIT = QUANTUM;
    localparam [CRW-1:0] ONE    = 1;
    localparam [DRR_CLASSES-1:0] MASK_RST = ({DRR_CLASSES{1'b1}} << 1);
    localparam [DRR_CLASSES-1:0] ONE_VEC  = ~MASK_RST;
    
    reg [DRR_CLASSES-1:0] curr_oh;
    reg [DRR_CLASSES-1:0] mask;
    reg [CRW-1:0]         credit;

    wire [DRR_CLASSES-1:0] masked_nonempty;
    wire [DRR_CLASSES-1:0] grant_masked;
    wire [DRR_CLASSES-1:0] grant_unmasked;
    wire                   no_mask;
    wire [DRR_CLASSES-1:0] rr_pick;
    wire                   stay;

    assign masked_nonempty = nonempty & mask;
    assign grant_masked    = masked_nonempty & (~masked_nonempty + ONE_VEC);
    assign grant_unmasked  = nonempty & (~nonempty + ONE_VEC);
    assign no_mask         = ~(|masked_nonempty);
    assign rr_pick         = no_mask ? grant_unmasked : grant_masked;
    assign stay            = (|(nonempty & curr_oh)) && (credit != {CRW{1'b0}});
    assign pick            = stay ? curr_oh : rr_pick;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            curr_oh <= ONE_VEC;
            mask    <= MASK_RST;
            credit  <=  Q_INIT;
        end
        else if (take && (|nonempty)) begin
            if (stay) begin
                credit <= credit - ONE;
            end
            else begin
                curr_oh <= rr_pick;
                mask    <= ~((rr_pick - ONE_VEC) | rr_pick);
                credit  <= Q_INIT - ONE;
            end
        end
    end
endmodule
