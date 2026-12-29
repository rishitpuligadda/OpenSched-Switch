module sync_fifo #(
    parameter WIDTH = 8,
    parameter DEPTH = 8
) (
    input                         clk,
    input  wire                   rst_n,
    input  wire                   wr_en,
    input  wire [WIDTH-1:0]       wr_data,
    input  wire                   rd_en,
    output reg                    full,
    output wire                   empty,
    output reg  [WIDTH-1:0]       rd_data,
    output reg  [$clog2(DEPTH):0] count,
    output wire                   overflow
);
    localparam ADDR_W = $clog2(DEPTH);
    localparam CNT_W  = ADDR_W + 1;
    localparam [CNT_W-1:0] MAX_COUNT   = DEPTH;
    localparam [CNT_W-1:0] ONE         = {{ADDR_W{1'b0}}, 1'b1};
    localparam [CNT_W-1:0] ALMOST_FULL = MAX_COUNT - ONE;
    localparam [CNT_W-1:0] ZERO        = {CNT_W{1'b0}};

    reg  [WIDTH-1:0]  memory [DEPTH-1:0];
    reg               emp_ul;
    reg  [ADDR_W-1:0] rd_ptr, wr_ptr;
    wire              do_write, do_read;
    wire [CNT_W-1:0]  count_next;
    wire              bypass, mem_wr, mem_rd;
    wire              is_one, is_almost_full;
    wire              empty_next, full_next;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_ptr <= {ADDR_W{1'b0}};
        end else if (mem_rd) begin
            rd_ptr <= rd_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= {ADDR_W{1'b0}};
        end else if (mem_wr) begin
            wr_ptr <= wr_ptr + {{(ADDR_W-1){1'b0}}, 1'b1};
        end
    end

    always @(posedge clk) begin
        if (do_write) begin
            memory[wr_ptr] <= wr_data;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            emp_ul <= 1'b0;
            full   <= 1'b0;
            count  <= ZERO;
        end else begin
            emp_ul <= ~empty_next;
            full   <= full_next;
            count  <= count_next;
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_data <= {WIDTH{1'b0}};
        end else if (bypass) begin
            rd_data <= wr_data;
        end else if (mem_rd) begin
            rd_data <= memory[rd_ptr];
        end
    end

    assign do_write       = wr_en && !full;
    assign do_read        = rd_en && !empty;
    assign is_one         = (count == ONE);
    assign is_almost_full = (count == ALMOST_FULL);
    assign bypass         = do_write && (empty || (is_one && do_read));
    assign mem_wr         = do_write && !bypass;
    assign mem_rd         = do_read  && !is_one;
    assign empty_next     = (empty || (is_one && do_read)) && !do_write;
    assign full_next      = (full  || (is_almost_full && do_write)) && !do_read;
    assign count_next     = count + {{ADDR_W{1'b0}}, do_write} - {{ADDR_W{1'b0}}, do_read};
    assign overflow       = full & wr_en;
    assign empty          = ~emp_ul;
endmodule

