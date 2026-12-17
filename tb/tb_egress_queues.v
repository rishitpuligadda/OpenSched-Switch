module tb_egress_queues;

	parameter WIDTH   = 16;
	parameter CLASSES = 8;
	parameter DEPTH   = 8;
	parameter CYCLES  = 60000;
	parameter SEED    = 3;

	localparam CW = $clog2(CLASSES);
	localparam QD = 2 * DEPTH;

	reg                clk;
	reg                rst_n;
	reg                in_valid;
	reg  [WIDTH-1:0]   in_data;
	reg                pop;
	reg  [CLASSES-1:0] class_sel;
	wire [CLASSES-1:0] class_pop = class_sel & {CLASSES{pop}};
	wire               drop;
	wire [WIDTH-1:0]   head_data;
	wire [CLASSES-1:0] class_nonempty;

	egress_queues #(
		.WIDTH   (WIDTH),
		.CLASSES (CLASSES),
		.DEPTH   (DEPTH)
	) dut (
		.clk            (clk),
		.rst_n          (rst_n),
		.in_valid       (in_valid),
		.in_data        (in_data),
		.class_pop      (class_pop),
		.head_data      (head_data),
		.class_nonempty (class_nonempty),
		.drop           (drop)
	);

	always #5 clk = ~clk;

	reg [WIDTH-1:0] expq [0:CLASSES*QD-1];
	integer         qh   [0:CLASSES-1];
	integer         qc   [0:CLASSES-1];
	integer         seqc [0:CLASSES-1];
	integer         got_count [0:CLASSES-1];

	integer errors;
	integer cycle;
	integer seed;
	integer p_in;
	integer p_pop;
	integer p_hot;
	integer p_bad;
	integer hot;
	integer injected;
	integer accepted;
	integer dropped;
	integer popped;
	integer flushed;
	integer cov_drop;
	integer cov_empty_pop;
	integer cov_last;
	integer cov_same;
	integer cov_other;
	integer cov_full_pop;
	integer cov_reset;
	integer cov_nosel;
	integer cov_peek;

	function integer rnd(input integer m);
		begin
			rnd = ($random(seed) & 32'h7fffffff) % m;
		end
	endfunction

	task report(input [8*40-1:0] what, input integer who);
		begin
			errors = errors + 1;
			if (errors <= 20)
				$display("FAIL cycle %0d: %0s (class %0d) | in_valid=%b in_class=%0d pop=%b class_sel=%0d | nonempty=%b drop=%b head=%0h",
					cycle, what, who, in_valid, in_data[CW-1:0], pop, class_sel, class_nonempty, drop, head_data);
		end
	endtask

	task clear_model;
		integer c;
		begin
			for (c = 0; c < CLASSES; c = c + 1) begin
				qh[c] = 0;
				qc[c] = 0;
			end
		end
	endtask

	function integer total_inflight(input integer dummy);
		integer c;
		begin
			total_inflight = 0;
			for (c = 0; c < CLASSES; c = c + 1)
				total_inflight = total_inflight + qc[c];
		end
	endfunction

	task drive;
		integer c;
		integer s;
		integer t;
		integer cw;
		begin
			c = rnd(CLASSES);
			if (rnd(100) < p_hot) c = hot;
			in_valid = (rnd(100) < p_in);
			if (in_valid) begin
				cw        = (seqc[c] << CW) | c;
				seqc[c]   = seqc[c] + 1;
				in_data   = cw[WIDTH-1:0];
			end
			else begin
				cw      = $random(seed);
				in_data = cw[WIDTH-1:0];
			end

			pop = (rnd(100) < p_pop);
			s   = rnd(CLASSES);
			t   = -1;
			for (c = 0; c < CLASSES; c = c + 1)
				if (t < 0 && qc[(s + c) % CLASSES] > 0)
					t = (s + c) % CLASSES;
			if (t < 0 || rnd(100) < p_bad) t = s;
			class_sel = {CLASSES{1'b0}};
			if (rnd(100) >= 5) class_sel = {{(CLASSES-1){1'b0}}, 1'b1} << t;
		end
	endtask

	task check_and_step;
		integer c;
		integer sel;
		integer icl;
		integer tail;
		reg     exp_drop;
		reg     do_pop;
		begin
			for (c = 0; c < CLASSES; c = c + 1)
				if (class_nonempty[c] !== (qc[c] > 0)) report("class_nonempty mismatch", c);

			icl      = in_data[CW-1:0];
			exp_drop = in_valid && (qc[icl] == DEPTH);
			if (drop !== exp_drop) report("drop mismatch", icl);

			sel = -1;
			for (c = 0; c < CLASSES; c = c + 1)
				if (class_sel[c]) sel = c;
			if (sel < 0 || !pop) begin
				if (head_data !== {WIDTH{1'b0}}) report("head_data not 0 with no pop requested", 0);
				do_pop = 1'b0;
				if (pop && sel < 0) cov_nosel = cov_nosel + 1;
				if (!pop && sel >= 0 && qc[sel] > 0) cov_peek = cov_peek + 1;
			end
			else begin
				if (qc[sel] > 0) begin
					if (head_data !== expq[sel*QD + qh[sel]]) report("head_data mismatch", sel);
				end
				do_pop = (qc[sel] > 0);
				if (qc[sel] == 0) cov_empty_pop = cov_empty_pop + 1;
			end
			if (do_pop && qc[sel] == 1)                  cov_last      = cov_last + 1;
			if (do_pop && qc[sel] == DEPTH)              cov_full_pop  = cov_full_pop + 1;
			if (exp_drop)                                cov_drop      = cov_drop + 1;
			if (in_valid && !exp_drop && do_pop && icl == sel) cov_same  = cov_same + 1;
			if (in_valid && !exp_drop && do_pop && icl != sel) cov_other = cov_other + 1;

			if (do_pop) begin
				qh[sel]        = (qh[sel] + 1) % QD;
				qc[sel]        = qc[sel] - 1;
				popped         = popped + 1;
				got_count[sel] = got_count[sel] + 1;
			end

			if (in_valid) begin
				injected = injected + 1;
				if (exp_drop) begin
					dropped = dropped + 1;
				end
				else begin
					tail                 = (qh[icl] + qc[icl]) % QD;
					expq[icl*QD + tail]  = in_data;
					qc[icl]              = qc[icl] + 1;
					accepted             = accepted + 1;
				end
			end
		end
	endtask

	task run_cycle;
		begin
			@(negedge clk);
			drive;
			#1;
			check_and_step;
			cycle = cycle + 1;
		end
	endtask

	task phase(input integer n, input integer pi, input integer pp, input integer ph, input integer pb);
		integer k;
		begin
			p_in  = pi;
			p_pop = pp;
			p_hot = ph;
			p_bad = pb;
			hot   = rnd(CLASSES);
			for (k = 0; k < n; k = k + 1) run_cycle;
		end
	endtask

	task reset_test;
		begin
			@(negedge clk);
			in_valid = 1'b0;
			pop      = 1'b0;
			#2;
			rst_n = 1'b0;
			#1;
			flushed = flushed + total_inflight(0);
			clear_model;
			cov_reset = cov_reset + 1;
			if (class_nonempty !== {CLASSES{1'b0}}) report("class_nonempty not 0 in reset", 0);
			if (drop !== 1'b0)                      report("drop not 0 in reset", 0);
			#6;
			@(negedge clk);
			rst_n = 1'b1;
		end
	endtask

	task drain;
		integer lim;
		begin
			lim   = 50 * CLASSES * DEPTH + 100;
			p_in  = 0;
			p_pop = 100;
			p_hot = 0;
			p_bad = 0;
			while (total_inflight(0) > 0 && lim > 0) begin
				run_cycle;
				lim = lim - 1;
			end
			if (total_inflight(0) > 0) begin
				errors = errors + 1;
				$display("FAIL: %0d cells stuck in the queues after draining", total_inflight(0));
			end
		end
	endtask

	integer k;
	integer min_class;
	integer seg;
	initial begin
		if (WIDTH < CW + 2 || WIDTH > 32) begin
			$display("FAIL: WIDTH must be between %0d and 32 for this testbench", CW + 2);
			$finish;
		end
		clk       = 1'b0;
		rst_n     = 1'b0;
		in_valid  = 1'b0;
		in_data   = {WIDTH{1'b0}};
		pop       = 1'b0;
		class_sel = {CLASSES{1'b0}};
		errors    = 0;
		cycle     = 0;
		seed      = SEED;
		p_in      = 0;
		p_pop     = 0;
		p_hot     = 0;
		p_bad     = 0;
		hot       = 0;
		injected  = 0;
		accepted  = 0;
		dropped   = 0;
		popped    = 0;
		flushed   = 0;
		cov_drop      = 0;
		cov_empty_pop = 0;
		cov_last      = 0;
		cov_same      = 0;
		cov_other     = 0;
		cov_full_pop  = 0;
		cov_reset     = 0;
		cov_nosel     = 0;
		cov_peek      = 0;
		for (k = 0; k < CLASSES; k = k + 1) begin
			seqc[k]      = 0;
			got_count[k] = 0;
		end
		clear_model;

		#23;
		@(negedge clk);
		rst_n = 1'b1;

		seg = CYCLES / 6;

		phase(seg, 50, 50, 0, 3);
		phase(seg, 90, 20, 0, 3);
		phase(seg / 2, 90, 30, 70, 3);
		reset_test;
		phase(seg / 2, 90, 30, 70, 3);
		phase(seg, 20, 90, 0, 3);
		phase(seg, 100, 100, 0, 5);
		phase(seg, 60, 60, 40, 10);

		drain;

		min_class = got_count[0];
		for (k = 0; k < CLASSES; k = k + 1)
			if (got_count[k] < min_class) min_class = got_count[k];

		$display("injected=%0d accepted=%0d dropped=%0d popped=%0d flushed_by_reset=%0d",
			injected, accepted, dropped, popped, flushed);
		$display("coverage: drops=%0d pop_of_empty=%0d pop_last=%0d pop_from_full=%0d push+pop_same_class=%0d push+pop_other_class=%0d resets=%0d min_cells_per_class=%0d",
			cov_drop, cov_empty_pop, cov_last, cov_full_pop, cov_same, cov_other, cov_reset, min_class);

		if (accepted != popped + flushed) begin
			errors = errors + 1;
			$display("FAIL: accepted (%0d) != popped (%0d) + flushed (%0d)", accepted, popped, flushed);
		end
		if (cov_drop == 0 || cov_empty_pop == 0 || cov_last == 0 || cov_full_pop == 0 ||
			cov_same == 0 || cov_other == 0 || cov_reset == 0 || min_class == 0 || cov_nosel == 0 || cov_peek == 0) begin
			errors = errors + 1;
			$display("FAIL: a corner case was never exercised");
		end

		$display("----------------------------------------");
		if (errors == 0)
			$display("PASS: %0d cycles, 0 errors (WIDTH=%0d CLASSES=%0d DEPTH=%0d)", cycle, WIDTH, CLASSES, DEPTH);
		else
			$display("FAIL: %0d errors in %0d cycles (WIDTH=%0d CLASSES=%0d DEPTH=%0d)", errors, cycle, WIDTH, CLASSES, DEPTH);
		$finish;
	end

endmodule
