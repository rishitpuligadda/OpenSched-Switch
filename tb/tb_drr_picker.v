module tb_drr_picker;
	parameter DRR_CLASSES = 6;
	parameter QUANTUM     = 3;
	parameter CYCLES      = 40000;
	parameter SEED        = 1;

	localparam D = DRR_CLASSES;

	reg              clk;
	reg              rst_n;
	reg  [D-1:0]     nonempty;
	reg              take;
	wire [D-1:0]     pick;

	drr_picker #(
		.DRR_CLASSES (D),
		.QUANTUM     (QUANTUM)
	) dut (
		.clk      (clk),
		.rst_n    (rst_n),
		.nonempty (nonempty),
		.take     (take),
		.pick     (pick)
	);

	always #5 clk = ~clk;

	integer seed;
	integer cycle;
	integer errors;
	integer mode;
	integer dens;
	integer p_take;
	integer known;
	integer cur;
	integer credit;
	integer exp_idx;
	integer got_idx;
	integer k, j, c, n;
	integer cnt [0:D-1];
	integer cov_continue, cov_expire, cov_emptymove, cov_selfwrap, cov_stall, cov_idletake, cov_unknown, cov_reset, cov_share;
	reg [31:0] r;
	reg any;
	reg uncertain;

	function integer rnd;
		input integer m;
		reg [31:0] x;
		begin
			x = $random(seed);
			rnd = x % m;
		end
	endfunction

	task report;
		input [255:0] what;
		begin
			errors = errors + 1;
			if (errors <= 15)
				$display("FAIL cycle %0d: %0s | nonempty=%b take=%b pick=%b | model cur=%0d credit=%0d known=%0d", cycle, what, nonempty, take, pick, cur, credit, known);
		end
	endtask

	task drive;
		begin
			nonempty = {D{1'b0}};
			case (mode)
				0: nonempty = {D{1'b1}};
				1: nonempty = {D{1'b1}};
				2: for (k = 0; k < D; k = k + 1) nonempty[k] = (rnd(100) < 50);
				3: for (k = 0; k < D; k = k + 1) nonempty[k] = (rnd(100) < 10);
				4: nonempty[(cycle / 37) % D] = 1'b1;
				5: begin
					nonempty = {D{1'b1}};
					nonempty[(cycle / 50) % D] = 1'b0;
				end
				6: for (k = 0; k < D; k = k + 1) nonempty[k] = (rnd(100) < 70);
				default: begin
					nonempty = {D{1'b1}};
					if (rnd(100) < 20) nonempty = {D{1'b0}};
				end
			endcase
			case (mode)
				0: p_take = 100;
				1: p_take = 70;
				2: p_take = 100;
				3: p_take = 90;
				4: p_take = 100;
				5: p_take = 85;
				6: p_take = 20;
				default: p_take = 100;
			endcase
			take = (rnd(100) < p_take);
		end
	endtask

	task check_and_step;
		begin
			any = |nonempty;
			n = 0;
			got_idx = -1;
			for (k = 0; k < D; k = k + 1)
				if (pick[k] === 1'b1) begin
					n = n + 1;
					got_idx = k;
				end
			if (^pick === 1'bx) report("pick has X or Z");
			if (n > 1) report("pick is not one-hot");
			if (n == 1 && nonempty[got_idx] !== 1'b1) report("picked a class that is empty");
			if (any && n == 0) report("output idle while a class has a cell (not work conserving)");
			if (!any && n != 0) report("picked something while every class is empty");

			if (any && n == 1) begin
				if (!known) begin
					cov_unknown = cov_unknown + 1;
				end
				else begin
					exp_idx = -1;
					if (nonempty[cur] && credit > 0) begin
						exp_idx = cur;
						cov_continue = cov_continue + 1;
					end
					else begin
						for (k = 1; k <= D; k = k + 1) begin
							j = (cur + k) % D;
							if (exp_idx < 0 && nonempty[j]) exp_idx = j;
						end
						if (nonempty[cur] && credit == 0) cov_expire = cov_expire + 1;
						if (!nonempty[cur]) cov_emptymove = cov_emptymove + 1;
						if (exp_idx == cur) cov_selfwrap = cov_selfwrap + 1;
					end
					if (got_idx != exp_idx) report("wrong class picked");
				end
				if (mode == 0) cnt[got_idx] = cnt[got_idx] + 1;
			end

			if (any && !take) cov_stall = cov_stall + 1;
			if (!any && take) cov_idletake = cov_idletake + 1;

			if (take && any && n == 1) begin
				if (known && got_idx == cur && credit > 0) credit = credit - 1;
				else begin
					cur    = got_idx;
					credit = QUANTUM - 1;
				end
				known = 1;
			end
		end
	endtask

	task do_reset;
		begin
			nonempty = {D{1'b0}};
			take     = 1'b0;
			rst_n    = 1'b0;
			known    = 0;
			cur      = 0;
			credit   = 0;
			repeat (3) @(posedge clk);
			#1 rst_n = 1'b1;
			cov_reset = cov_reset + 1;
		end
	endtask

	initial begin
		clk = 0; rst_n = 1; nonempty = 0; take = 0;
		seed = SEED; errors = 0; cycle = 0; mode = 0;
		known = 0; cur = 0; credit = 0;
		cov_continue = 0; cov_expire = 0; cov_emptymove = 0; cov_selfwrap = 0;
		cov_stall = 0; cov_idletake = 0; cov_unknown = 0; cov_reset = 0; cov_share = 0;
		for (c = 0; c < D; c = c + 1) cnt[c] = 0;
		#1 do_reset;

		for (cycle = 0; cycle < CYCLES; cycle = cycle + 1) begin
			mode = (cycle / 1500) % 8;
			if (cycle == CYCLES / 2) do_reset;
			if (mode == 0 && (cycle % 1500) == 0)
				for (c = 0; c < D; c = c + 1) cnt[c] = 0;
			@(posedge clk);
			#1 drive;
			#3 check_and_step;
			if (mode == 0 && (cycle % 1500) == 1499) begin
				k = cnt[0];
				j = cnt[0];
				for (c = 1; c < D; c = c + 1) begin
					if (cnt[c] < k) k = cnt[c];
					if (cnt[c] > j) j = cnt[c];
				end
				cov_share = cov_share + 1;
				if (j - k > 2 * QUANTUM) begin
					errors = errors + 1;
					$display("FAIL cycle %0d: unfair shares under saturation, min=%0d max=%0d (allowed spread %0d)", cycle, k, j, 2 * QUANTUM);
				end
			end
		end

		$display("coverage: continue=%0d credit_expired=%0d cur_empty_move=%0d only_class_refreshed=%0d stalled=%0d idle_take=%0d first_pick_unchecked=%0d resets=%0d share_windows=%0d",
			cov_continue, cov_expire, cov_emptymove, cov_selfwrap, cov_stall, cov_idletake, cov_unknown, cov_reset, cov_share);
		if ((QUANTUM > 1 && cov_continue == 0) || cov_expire == 0 || (D > 1 && cov_emptymove == 0) || cov_stall == 0 || cov_idletake == 0 || cov_reset == 0 || cov_share == 0 || (D > 1 && cov_selfwrap == 0)) begin
			errors = errors + 1;
			$display("FAIL: corner case never exercised");
		end
		if (errors == 0) $display("PASS: %0d cycles, 0 errors (DRR_CLASSES=%0d QUANTUM=%0d)", CYCLES, D, QUANTUM);
		else             $display("FAIL: %0d errors in %0d cycles (DRR_CLASSES=%0d QUANTUM=%0d)", errors, CYCLES, D, QUANTUM);
		$finish;
	end
endmodule
