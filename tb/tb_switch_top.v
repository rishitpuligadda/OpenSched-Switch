module tb_switch_top;

	parameter N      = 4;
	parameter WIDTH  = 16;
	parameter DEPTH  = 8;
	parameter CYCLES = 60000;
	parameter SEED   = 5;

	localparam AW = $clog2(N);
	localparam QD = 2 * DEPTH;

	reg                clk;
	reg                rst_n;
	reg  [N-1:0]       in_valid;
	reg  [N*AW-1:0]    in_dst;
	reg  [N*WIDTH-1:0] in_data;
	wire [N-1:0]       overflow;
	wire [N-1:0]       out_valid;
	wire [N*WIDTH-1:0] out_data;

	switch_top #(
		.N     (N),
		.WIDTH (WIDTH),
		.DEPTH (DEPTH)
	) dut (
		.clk       (clk),
		.rst_n     (rst_n),
		.in_valid  (in_valid),
		.in_dst    (in_dst),
		.in_data   (in_data),
		.overflow  (overflow),
		.out_valid (out_valid),
		.out_data  (out_data)
	);

	always #5 clk = ~clk;

	reg [WIDTH-1:0] expq       [0:N*N*QD-1];
	integer         qh         [0:N*N-1];
	integer         qc         [0:N*N-1];
	integer         seqc       [0:N*N-1];
	integer         pair_count [0:N*N-1];
	integer         burst_dst  [0:N-1];
	integer         burst_left [0:N-1];
	integer         tdst       [0:N-1];
	reg [WIDTH-1:0] tcell      [0:N-1];
	reg             tovf       [0:N-1];

	integer errors;
	integer cycle;
	integer seed;
	integer p_load;
	integer p_hot;
	integer mode;
	integer hot;
	integer injected;
	integer accepted;
	integer dropped;
	integer delivered;
	integer flushed;
	integer cov_ovf;
	integer cov_all_out;
	integer cov_reset;
	integer max_out;
	integer sat_start;
	integer sat_end;
	integer sat_cycles;

	function integer rnd(input integer m);
		begin
			rnd = ($random(seed) & 32'h7fffffff) % m;
		end
	endfunction

	task report(input [8*40-1:0] what, input integer who);
		begin
			errors = errors + 1;
			if (errors <= 20)
				$display("FAIL cycle %0d: %0s (port %0d) | in_valid=%b overflow=%b out_valid=%b",
					cycle, what, who, in_valid, overflow, out_valid);
		end
	endtask

	task clear_model;
		integer p;
		begin
			for (p = 0; p < N*N; p = p + 1) begin
				qh[p] = 0;
				qc[p] = 0;
			end
		end
	endtask

	function integer total_inflight(input integer dummy);
		integer p;
		begin
			total_inflight = 0;
			for (p = 0; p < N*N; p = p + 1)
				total_inflight = total_inflight + qc[p];
		end
	endfunction

	task drive;
		integer i;
		integer d;
		integer cw;
		begin
			for (i = 0; i < N; i = i + 1) begin
				d = rnd(N);
				case (mode)
					1: begin
						if (rnd(100) < p_hot) d = hot;
					end
					2: begin
						d = (i + hot) % N;
					end
					3: begin
						if (burst_left[i] == 0) begin
							burst_dst[i]  = rnd(N);
							burst_left[i] = 1 + rnd(16);
						end
						d             = burst_dst[i];
						burst_left[i] = burst_left[i] - 1;
					end
					default: begin
					end
				endcase
				tdst[i] = d;
				cw      = (seqc[i*N + d] << AW) | i;
				if (rnd(100) < p_load) begin
					in_valid[i]       = 1'b1;
					seqc[i*N + d]     = seqc[i*N + d] + 1;
					tcell[i]          = cw[WIDTH-1:0];
					in_dst[i*AW +: AW]    = d[AW-1:0];
					in_data[i*WIDTH +: WIDTH] = cw[WIDTH-1:0];
				end
				else begin
					in_valid[i] = 1'b0;
					cw          = $random(seed);
					d           = rnd(N);
					tdst[i]     = d;
					in_dst[i*AW +: AW]    = d[AW-1:0];
					in_data[i*WIDTH +: WIDTH] = cw[WIDTH-1:0];
				end
			end
		end
	endtask

	task check_cycle;
		integer i;
		integer j;
		integer d;
		integer pair;
		integer src;
		integer nvalid;
		integer tail;
		reg     exp_ovf;
		reg [WIDTH-1:0] got;
		begin
			for (i = 0; i < N; i = i + 1) begin
				d       = tdst[i];
				exp_ovf = in_valid[i] && (qc[i*N + d] == DEPTH);
				tovf[i] = exp_ovf;
				if (overflow[i] !== exp_ovf) report("overflow mismatch", i);
				if (exp_ovf) cov_ovf = cov_ovf + 1;
			end

			nvalid = 0;
			for (j = 0; j < N; j = j + 1) begin
				if (^out_valid[j] === 1'bx) report("out_valid is X", j);
				if (out_valid[j] === 1'b1) begin
					nvalid = nvalid + 1;
					got    = out_data[j*WIDTH +: WIDTH];
					src    = got[AW-1:0];
					pair   = src*N + j;
					if (qc[pair] == 0) begin
						report("unexpected cell at output", j);
					end
					else begin
						if (got !== expq[pair*QD + qh[pair]])
							report("wrong or out-of-order cell", j);
						qh[pair]         = (qh[pair] + 1) % QD;
						qc[pair]         = qc[pair] - 1;
						delivered        = delivered + 1;
						pair_count[pair] = pair_count[pair] + 1;
					end
				end
			end
			if (nvalid > max_out) max_out = nvalid;
			if (nvalid == N)      cov_all_out = cov_all_out + 1;

			for (i = 0; i < N; i = i + 1) begin
				if (in_valid[i]) begin
					injected = injected + 1;
					d        = tdst[i];
					pair     = i*N + d;
					if (!tovf[i]) begin
						tail               = (qh[pair] + qc[pair]) % QD;
						expq[pair*QD + tail] = tcell[i];
						qc[pair]           = qc[pair] + 1;
						accepted           = accepted + 1;
					end
					else begin
						dropped = dropped + 1;
					end
				end
			end
		end
	endtask

	task run_cycle;
		begin
			@(negedge clk);
			drive;
			#1;
			check_cycle;
			cycle = cycle + 1;
		end
	endtask

	task phase(input integer n, input integer load, input integer m, input integer ph);
		integer k;
		integer b;
		begin
			p_load = load;
			mode   = m;
			p_hot  = ph;
			hot    = rnd(N);
			for (b = 0; b < N; b = b + 1) burst_left[b] = 0;
			for (k = 0; k < n; k = k + 1) run_cycle;
		end
	endtask

	task reset_test;
		begin
			@(negedge clk);
			in_valid = {N{1'b0}};
			#2;
			rst_n = 1'b0;
			#1;
			flushed   = flushed + total_inflight(0);
			clear_model;
			cov_reset = cov_reset + 1;
			if (out_valid !== {N{1'b0}}) report("out_valid not 0 in reset", 0);
			if (overflow !== {N{1'b0}})  report("overflow not 0 in reset", 0);
			#6;
			@(negedge clk);
			rst_n = 1'b1;
		end
	endtask

	task drain;
		integer lim;
		begin
			lim = 100 * N * DEPTH + 1000;
			p_load = 0;
			mode   = 0;
			while (total_inflight(0) > 0 && lim > 0) begin
				run_cycle;
				lim = lim - 1;
			end
			if (total_inflight(0) > 0) begin
				errors = errors + 1;
				$display("FAIL: %0d cells stuck inside the switch after draining", total_inflight(0));
			end
		end
	endtask

	integer k;
	integer min_pair;
	integer seg;
	initial begin
		if (WIDTH < AW + 4 || WIDTH > 32) begin
			$display("FAIL: WIDTH must be between %0d and 32 for this testbench", AW + 4);
			$finish;
		end
		clk         = 1'b0;
		rst_n       = 1'b0;
		in_valid    = {N{1'b0}};
		in_dst      = {N*AW{1'b0}};
		in_data     = {N*WIDTH{1'b0}};
		errors      = 0;
		cycle       = 0;
		seed        = SEED;
		p_load      = 0;
		p_hot       = 0;
		mode        = 0;
		hot         = 0;
		injected    = 0;
		accepted    = 0;
		dropped     = 0;
		delivered   = 0;
		flushed     = 0;
		cov_ovf     = 0;
		cov_all_out = 0;
		cov_reset   = 0;
		max_out     = 0;
		for (k = 0; k < N*N; k = k + 1) begin
			seqc[k]       = 0;
			pair_count[k] = 0;
		end
		for (k = 0; k < N; k = k + 1) begin
			burst_dst[k]  = 0;
			burst_left[k] = 0;
			tdst[k]       = 0;
			tcell[k]      = {WIDTH{1'b0}};
			tovf[k]       = 1'b0;
		end
		clear_model;

		#23;
		@(negedge clk);
		rst_n = 1'b1;

		seg = CYCLES / 6;

		phase(seg, 50, 0, 0);

		sat_start = delivered;
		phase(seg, 100, 0, 0);
		sat_end    = delivered;
		sat_cycles = seg;

		phase(seg / 2, 90, 1, 80);
		reset_test;
		phase(seg / 2, 90, 1, 80);
		phase(seg, 100, 2, 0);
		phase(seg, 80, 3, 0);
		phase(seg, 15, 0, 0);

		drain;

		min_pair = pair_count[0];
		for (k = 0; k < N*N; k = k + 1)
			if (pair_count[k] < min_pair) min_pair = pair_count[k];

		$display("injected=%0d accepted=%0d dropped(overflow)=%0d delivered=%0d flushed_by_reset=%0d",
			injected, accepted, dropped, delivered, flushed);
		$display("saturated uniform: %0d cells in %0d cycles = %0f per cycle (max %0d)",
			sat_end - sat_start, sat_cycles, (sat_end - sat_start) * 1.0 / sat_cycles, N);
		$display("coverage: overflow=%0d cycles_all_outputs_busy=%0d max_outputs_in_a_cycle=%0d resets=%0d min_cells_per_pair=%0d",
			cov_ovf, cov_all_out, max_out, cov_reset, min_pair);

		if (accepted != delivered + flushed) begin
			errors = errors + 1;
			$display("FAIL: accepted (%0d) != delivered (%0d) + flushed (%0d)", accepted, delivered, flushed);
		end
		if (min_pair == 0) begin
			errors = errors + 1;
			$display("FAIL: some input/output pair never delivered a cell");
		end
		if (cov_ovf == 0 || cov_reset == 0) begin
			errors = errors + 1;
			$display("FAIL: a corner case was never exercised");
		end

		$display("----------------------------------------");
		if (errors == 0)
			$display("PASS: %0d cycles, 0 errors (N=%0d WIDTH=%0d DEPTH=%0d)", cycle, N, WIDTH, DEPTH);
		else
			$display("FAIL: %0d errors in %0d cycles (N=%0d WIDTH=%0d DEPTH=%0d)", errors, cycle, N, WIDTH, DEPTH);
		$finish;
	end

endmodule
