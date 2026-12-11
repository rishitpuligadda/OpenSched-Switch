module egress_queues #(
    parameter WIDTH   = 16,
    parameter CLASSES = 8,
    parameter DEPTH   = 8
)(
    output                       drop,
    output reg [WIDTH-1:0]       head_data,
    output [CLASSES-1:0]         class_nonempty,
    input  [$clog2(CLASSES)-1:0] class_sel,
    input  [WIDTH-1:0]           in_data,
    input                        in_valid,
    input                        clk,
    input                        rst_n,
    input                        pop
);
    localparam CLASS_W = $clog2(CLASSES);

    wire [CLASSES-1:0]       fifo_empty;
    wire [CLASSES-1:0]       fifo_overflow;
    wire [CLASSES*WIDTH-1:0] fifo_head;
    integer                  k;

    assign class_nonempty = ~fifo_empty;
    assign drop           = |fifo_overflow;

    genvar i;
    generate
        for (i = 0; i < CLASSES; i = i + 1) begin : g_class
            localparam [CLASS_W-1:0] CLASS_ID = i[CLASS_W-1:0];

            wire fifo_wr_en;
            wire fifo_rd_en;

            assign fifo_wr_en = in_valid && (in_data[CLASS_W-1:0] == CLASS_ID);
            assign fifo_rd_en = pop      && (class_sel == CLASS_ID);

            sync_fifo #(
                .WIDTH (WIDTH),
                .DEPTH (DEPTH)
            ) u_fifo (
                .clk      (clk),
                .rst_n    (rst_n),
                .wr_en    (fifo_wr_en),
                .wr_data  (in_data),
                .rd_en    (fifo_rd_en),
                .full     (),
                .empty    (fifo_empty[i]),
                .rd_data  (fifo_head[i*WIDTH +: WIDTH]),
                .count    (),
                .overflow (fifo_overflow[i])
            );
        end
    endgenerate

    always @(*) begin
        head_data = {WIDTH{1'b0}};
        for (k = 0; k < CLASSES; k = k + 1) begin
            if (class_sel == k[CLASS_W-1:0]) begin
                head_data = fifo_head[k*WIDTH +: WIDTH];
            end
        end
    end

endmodule
