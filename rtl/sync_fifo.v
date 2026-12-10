module sync_fifo #(
    parameter WIDTH = 8,
    parameter DEPTH = 8
) (
    input                             clk,
    input wire                        rst_n,
    input wire                        wr_en,
    input wire  [WIDTH-1:0]           wr_data,
    input wire                        rd_en,
    output reg                        full,
    output reg                        empty,
    output wire [WIDTH-1:0]           rd_data,
    output wire  [$clog2(DEPTH):0]    count,
    output wire                       overflow
);
	reg  [WIDTH-1:0] memory [DEPTH-1:0];
	reg  [$clog2(DEPTH):0] rd_ptr, wr_ptr;
	wire [$clog2(DEPTH):0] rd_next, wr_next;

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			rd_ptr  <= {($clog2(DEPTH)+1){1'b0}};
		end
		else if (!empty && rd_en) begin
			rd_ptr  <= rd_ptr + {{$clog2(DEPTH){1'b0}}, 1'b1};
		end
	end

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			wr_ptr <= {($clog2(DEPTH)+1){1'b0}};
		end
		else if (!full && wr_en) begin
			memory[wr_ptr[($clog2(DEPTH))-1:0]] <= wr_data;
			wr_ptr                              <= wr_ptr + {{$clog2(DEPTH){1'b0}}, 1'b1};
		end
	end

	always @(posedge clk or negedge rst_n) begin
		if (!rst_n) begin
			empty <= 1'b1;
			full  <= 1'b0;
		end
		else begin
			empty <= (wr_next == rd_next); 
			full  <= (wr_next[$clog2(DEPTH)] != rd_next[$clog2(DEPTH)]) && (wr_next[$clog2(DEPTH)-1:0] == rd_next[$clog2(DEPTH)-1:0]);
		end
	end
	
	assign rd_next  = (rd_en && !empty) ? (rd_ptr + {{$clog2(DEPTH){1'b0}}, 1'b1}) : rd_ptr;
	assign wr_next  = (wr_en && !full)  ? (wr_ptr + {{$clog2(DEPTH){1'b0}}, 1'b1}) : wr_ptr;
	assign count    = wr_ptr - rd_ptr;
	assign overflow = full & wr_en;
	assign rd_data  = memory[rd_ptr[($clog2(DEPTH))-1:0]];
endmodule
