module islip_sched #(
	parameter N = 4
) (
	input             clk,
	input             rst_n,
	input  [N*N-1:0]  req,
	output [N*N-1:0]  match
);
	localparam AW = $clog2(N);

	wire [N*N-1:0] col_req;
	wire [N*N-1:0] grant;
	wire [N*N-1:0] acc_req;
	wire [N*N-1:0] acc_grant;

	assign match = acc_grant & req;

	genvar i;
	genvar j;

	generate
		for (i = 0; i < N; i = i + 1) begin : g_row
			for (j = 0; j < N; j = j + 1) begin : g_col
				assign col_req[j*N + i] = req[i*N + j];
				assign acc_req[i*N + j] = grant[j*N + i];
			end
		end
	endgenerate

	generate
		for (j = 0; j < N; j = j + 1) begin : g_out
			reg [AW-1:0] gp;
			reg [AW-1:0] gp_next;
			reg          gp_hit;
			integer      ii;
			integer      nx;

			rr_arbiter #(
				.N (N)
			) u_grant (
				.clk   (clk),
				.rst_n (rst_n),
				.ptr   (gp),
				.req   (col_req[j*N +: N]),
				.grant (grant[j*N +: N])
			);

			always @(*) begin
				gp_hit  = 1'b0;
				gp_next = {AW{1'b0}};
				nx      = 0;
				for (ii = 0; ii < N; ii = ii + 1) begin
					if (match[ii*N + j]) begin
						gp_hit = 1'b1;
						nx     = ii + 1;
						if (nx >= N)
							nx = 0;
						gp_next = nx[AW-1:0];
					end
				end
			end

			always @(posedge clk or negedge rst_n) begin
				if (!rst_n)
					gp <= {AW{1'b0}};
				else if (gp_hit)
					gp <= gp_next;
			end
		end
	endgenerate

	generate
		for (i = 0; i < N; i = i + 1) begin : g_in
			reg [AW-1:0] ap;
			reg [AW-1:0] ap_next;
			reg          ap_hit;
			integer      jj;
			integer      nx;

			rr_arbiter #(
				.N (N)
			) u_accept (
				.clk   (clk),
				.rst_n (rst_n),
				.ptr   (ap),
				.req   (acc_req[i*N +: N]),
				.grant (acc_grant[i*N +: N])
			);

			always @(*) begin
				ap_hit  = 1'b0;
				ap_next = {AW{1'b0}};
				nx      = 0;
				for (jj = 0; jj < N; jj = jj + 1) begin
					if (match[i*N + jj]) begin
						ap_hit = 1'b1;
						nx     = jj + 1;
						if (nx >= N)
							nx = 0;
						ap_next = nx[AW-1:0];
					end
				end
			end

			always @(posedge clk or negedge rst_n) begin
				if (!rst_n)
					ap <= {AW{1'b0}};
				else if (ap_hit)
					ap <= ap_next;
			end
		end
	endgenerate
endmodule
