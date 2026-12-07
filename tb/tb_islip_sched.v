module tb_islip_sched;

	parameter N        = 4;
	parameter CYCLES   = 50000;
	parameter DENSITY  = 50;
	parameter SEED     = 11;
	parameter EXACT    = 0;
	parameter STRICT   = 1;

	reg              clk;
	reg              rst_n;
	reg  [N*N-1:0]   req;
	wire [N*N-1:0]   match;

	islip_sched #(.N(N)) dut (
		.clk   (clk),
		.rst_n (rst_n),
		.req   (req),
		.match (match)
	);

	always #5 clk = ~clk;

	integer gp [0:N-1];
	integer ap [0:N-1];
	reg [N-1:0] mg [0:N-1];
	reg [N-1:0] ma [0:N-1];

	integer errors;
	integer cycle;
	integer seed;
	integer total_match;
	integer sat_cycles;
	integer pair_cnt [0:N*N-1];

	function [N-1:0] rr;
		input [N-1:0] r;
		input integer p;
		integer q;
		integer idx;
		reg     found;
		begin
			rr    = {N{1'b0}};
			found = 1'b0;
			for (q = 0; q < N; q = q + 1) begin
				idx = (p + q) % N;
				if (!found && r[idx]) begin
					rr[idx] = 1'b1;
					found   = 1'b1;
				end
			end
		end
	endfunction

	function integer rnd;
		input integer m;
		begin
			rnd = ($random(seed) & 32'h7fffffff) % m;
		end
	endfunction

	reg [N*N-1:0] exp_match;
	reg [N-1:0]   colv;
	reg [N-1:0]   rowv;
	reg [N-1:0]   nmg [0:N-1];
	reg [N-1:0]   nma [0:N-1];
	integer       i;
	integer       j;
	integer       k;
	integer       cnt;

	task model_reset;
		begin
			for (i = 0; i < N; i = i + 1) begin
				gp[i] = 0;
				ap[i] = 0;
				mg[i] = {N{1'b0}};
				ma[i] = {N{1'b0}};
			end
		end
	endtask

	task check_and_step;
		begin
			for (i = 0; i < N; i = i + 1)
				for (j = 0; j < N; j = j + 1)
					exp_match[i*N + j] = ma[i][j] & req[i*N + j];

			if (EXACT && match !== exp_match) begin
				errors = errors + 1;
				if (errors <= 20)
					$display("FAIL cycle %0d: match=%b expected=%b req=%b", cycle, match, exp_match, req);
			end

			for (i = 0; i < N; i = i + 1) begin
				cnt = 0;
				for (j = 0; j < N; j = j + 1)
					if (match[i*N + j]) cnt = cnt + 1;
				if (cnt > 1) begin
					errors = errors + 1;
					if (errors <= 20) $display("FAIL cycle %0d: input %0d matched %0d outputs", cycle, i, cnt);
				end
			end
			for (j = 0; j < N; j = j + 1) begin
				cnt = 0;
				for (i = 0; i < N; i = i + 1)
					if (match[i*N + j]) cnt = cnt + 1;
				if (cnt > 1) begin
					errors = errors + 1;
					if (errors <= 20) $display("FAIL cycle %0d: output %0d matched %0d inputs", cycle, j, cnt);
				end
			end
			if (STRICT && (match & ~req) !== {(N*N){1'b0}}) begin
				errors = errors + 1;
				if (errors <= 20) $display("FAIL cycle %0d: match without request", cycle);
			end

			for (i = 0; i < N; i = i + 1)
				for (j = 0; j < N; j = j + 1)
					if (match[i*N + j]) begin
						total_match = total_match + 1;
						pair_cnt[i*N + j] = pair_cnt[i*N + j] + 1;
					end

			for (j = 0; j < N; j = j + 1) begin
				for (i = 0; i < N; i = i + 1)
					colv[i] = req[i*N + j];
				nmg[j] = rr(colv, gp[j]);
			end
			for (i = 0; i < N; i = i + 1) begin
				for (j = 0; j < N; j = j + 1)
					rowv[j] = mg[j][i];
				nma[i] = rr(rowv, ap[i]);
			end

			for (j = 0; j < N; j = j + 1)
				for (i = 0; i < N; i = i + 1)
					if (exp_match[i*N + j]) gp[j] = (i + 1) % N;
			for (i = 0; i < N; i = i + 1)
				for (j = 0; j < N; j = j + 1)
					if (exp_match[i*N + j]) ap[i] = (j + 1) % N;

			for (i = 0; i < N; i = i + 1) begin
				mg[i] = nmg[i];
				ma[i] = nma[i];
			end
		end
	endtask

	task drive_density;
		input integer d;
		begin
			for (k = 0; k < N*N; k = k + 1)
				req[k] = (rnd(100) < d);
		end
	endtask

	task run_cycle;
		input integer d;
		begin
			@(negedge clk);
			if (d >= 100) req = {(N*N){1'b1}};
			else          drive_density(d);
			#1;
			check_and_step;
			cycle = cycle + 1;
		end
	endtask

	integer n;
	integer min_pair;
	integer max_pair;
	integer ph;
	initial begin
		clk         = 1'b0;
		rst_n       = 1'b0;
		req         = {(N*N){1'b0}};
		errors      = 0;
		cycle       = 0;
		seed        = SEED;
		total_match = 0;
		for (k = 0; k < N*N; k = k + 1) pair_cnt[k] = 0;
		model_reset;

		#23;
		@(negedge clk);
		rst_n = 1'b1;

		for (ph = 0; ph < 5; ph = ph + 1) begin
			for (n = 0; n < CYCLES / 5; n = n + 1)
				run_cycle(ph == 0 ? DENSITY : ph == 1 ? 15 : ph == 2 ? 85 : ph == 3 ? 5 : 30);
			if (ph == 2) begin
				@(negedge clk);
				#2;
				rst_n = 1'b0;
				#1;
				model_reset;
				#6;
				@(negedge clk);
				rst_n = 1'b1;
			end
		end

		total_match = 0;
		for (k = 0; k < N*N; k = k + 1) pair_cnt[k] = 0;
		sat_cycles = 4000;
		for (n = 0; n < sat_cycles; n = n + 1)
			run_cycle(100);

		min_pair = pair_cnt[0];
		max_pair = pair_cnt[0];
		for (k = 0; k < N*N; k = k + 1) begin
			if (pair_cnt[k] < min_pair) min_pair = pair_cnt[k];
			if (pair_cnt[k] > max_pair) max_pair = pair_cnt[k];
		end
		$display("saturated: %0d matches in %0d cycles = %0f per cycle (max %0d), per-pair min=%0d max=%0d",
			total_match, sat_cycles, total_match * 1.0 / sat_cycles, N, min_pair, max_pair);

		if (min_pair == 0) begin
			errors = errors + 1;
			$display("FAIL: an input/output pair was starved under saturation");
		end

		$display("----------------------------------------");
		if (errors == 0)
			$display("PASS: %0d cycles, 0 errors (N=%0d)", cycle, N);
		else
			$display("FAIL: %0d errors in %0d cycles (N=%0d)", errors, cycle, N);
		$finish;
	end

endmodule
