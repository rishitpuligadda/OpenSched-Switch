module tb_egress_top;
	parameter WIDTH    = 16;
	parameter CLASSES  = 8;
	parameter DEPTH    = 8;
	parameter LSB_HIGH = 1;
	parameter NUM_STRICT = 2;
	parameter QUANTUM    = 3;
	parameter CYCLES   = 100000;
	parameter SEED     = 1;

	localparam CW = $clog2(CLASSES);
	localparam QD = 2 * DEPTH;
	localparam DC = CLASSES - NUM_STRICT;

	reg              clk;
	reg              rst_n;
	reg              in_valid;
	reg              out_ready;
	reg  [WIDTH-1:0] in_data;
	wire             drop;
	wire             out_valid;
	wire [WIDTH-1:0] out_data;
	wire [WIDTH-1:0] head_data = dut.head_data;
	reg              mv;
	reg [WIDTH-1:0]  md;
	reg [WIDTH-1:0]  pcell;
	reg              cl;
	integer          cov_hold;

	egress_top #(
		.WIDTH    (WIDTH),
		.CLASSES  (CLASSES),
		.DEPTH    (DEPTH),
		.LSB_HIGH (LSB_HIGH),
		.NUM_STRICT (NUM_STRICT),
		.QUANTUM (QUANTUM)
	) dut (
		.clk       (clk),
		.rst_n     (rst_n),
		.in_valid  (in_valid),
		.in_data   (in_data),
		.out_ready (out_ready),
		.out_valid (out_valid),
		.drop      (drop),
		.out_data  (out_data)
	);

	always #5 clk = ~clk;

	reg [WIDTH-1:0] expq [0:CLASSES*QD-1];
	integer qh [0:CLASSES-1];
	integer qc [0:CLASSES-1];
	integer got [0:CLASSES-1];

	integer seed;
	integer cycle;
	integer errors;
	integer injected, accepted, dropped, popped, flushed;
	integer cov_multi, cov_drop, cov_idle, cov_reset;
	integer mode;
	integer p_valid;
	integer p_ready;
	integer cov_stall;
	integer cov_lowpop;
	integer dknown, dcur, dcredit, ssel, sany, dany, dk, dj, ucls;
	integer cov_preempt, cov_drrpop, cov_drrmulti, cov_drrcont, cov_drrexp, cov_drrmove;
	integer c, sel, icl, tail, t;
	reg [31:0] cw;
	reg exp_drop;

	function integer rnd;
		input integer m;
		reg [31:0] x;
		begin
			x = $random(seed);
			rnd = x % m;
		end
	endfunction

	task report;
		input [511:0] what;
		begin
			errors = errors + 1;
			if (errors <= 15)
				$display("FAIL cycle %0d: %0s | in_valid=%b in_class=%0d head=%0h drop=%b", cycle, what, in_valid, in_data[CW-1:0], head_data, drop);
		end
	endtask

	task drive;
		begin
			in_valid  = (rnd(100) < p_valid);
			out_ready = (rnd(100) < p_ready);
			cw       = $random(seed);
			in_data  = cw[WIDTH-1:0];
			case (mode)
				1: in_data[CW-1:0] = CLASSES - 1;
				2: in_data[CW-1:0] = (rnd(4) == 0) ? 0 : CLASSES - 1;
				3: in_data[CW-1:0] = rnd(2) ? 0 : 1;
				4: in_data[CW-1:0] = (DC > 0) ? NUM_STRICT + rnd(DC) : rnd(CLASSES);
				5: in_data[CW-1:0] = (DC > 0 && rnd(100) < 85) ? NUM_STRICT + rnd(DC) : rnd(CLASSES);
				default: ;
			endcase
		end
	endtask

	task check_and_step;
		integer n;
		begin
			cl   = !mv || out_ready;
			n    = 0;
			sel  = -1;
			ssel = -1;
			sany = 0;
			dany = 0;
			for (c = 0; c < NUM_STRICT; c = c + 1)
				if (qc[c] > 0) begin
					sany = 1;
					if (LSB_HIGH) begin
						if (ssel < 0) ssel = c;
					end
					else ssel = c;
				end
			for (c = NUM_STRICT; c < CLASSES; c = c + 1)
				if (qc[c] > 0) dany = 1;
			if (sany) sel = ssel;
			else if (dany) begin
				if (!dknown) sel = -2;
				else if (qc[NUM_STRICT + dcur] > 0 && dcredit > 0) begin
					sel = NUM_STRICT + dcur;
					cov_drrcont = cov_drrcont + 1;
				end
				else begin
					for (dk = 1; dk <= DC; dk = dk + 1) begin
						dj = (dcur + dk) % DC;
						if (sel < 0 && qc[NUM_STRICT + dj] > 0) sel = NUM_STRICT + dj;
					end
					if (qc[NUM_STRICT + dcur] > 0 && dcredit == 0) cov_drrexp = cov_drrexp + 1;
					if (qc[NUM_STRICT + dcur] == 0) cov_drrmove = cov_drrmove + 1;
				end
			end
			if (sel == -2 && cl) begin
				ucls = head_data[CW-1:0];
				if (ucls < NUM_STRICT || qc[ucls] == 0) begin
					report("first DRR pick after reset is not a waiting DRR class");
					sel = -1;
				end
				else sel = ucls;
			end
			for (c = 0; c < CLASSES; c = c + 1)
				if (qc[c] > 0) n = n + 1;
			if (n > 1) cov_multi = cov_multi + 1;
			if (n == 0) cov_idle = cov_idle + 1;

			if (out_valid !== mv) report("out_valid mismatch");
			if (mv && out_data !== md) report("out_data mismatch");
			if (mv && !out_ready) cov_hold = cov_hold + 1;
			if (sel < 0 || !cl) begin
				if (head_data !== {WIDTH{1'b0}}) report("head_data not 0 while idle or stalled");
				if (!cl && (sel >= 0 || sel == -2)) cov_stall = cov_stall + 1;
			end
			else begin
				if (head_data !== expq[sel*QD + qh[sel]]) report("wrong head_data (wrong class or cell)");
			end

			icl      = in_data[CW-1:0];
			exp_drop = in_valid && (qc[icl] == DEPTH);
			if (drop !== exp_drop) report("drop mismatch");
			if (exp_drop) cov_drop = cov_drop + 1;

			if (in_valid) injected = injected + 1;
			if (sel >= 0 && cl) begin
				pcell = expq[sel*QD + qh[sel]];
				if (sel >= NUM_STRICT) begin
					cov_drrpop = cov_drrpop + 1;
					for (c = NUM_STRICT; c < CLASSES; c = c + 1)
						if (c != sel && qc[c] > 0) cov_drrmulti = cov_drrmulti + 1;
					if (dknown && sel - NUM_STRICT == dcur && dcredit > 0) dcredit = dcredit - 1;
					else begin
						dcur    = sel - NUM_STRICT;
						dcredit = QUANTUM - 1;
					end
					dknown = 1;
				end
				else if (dany) cov_preempt = cov_preempt + 1;
				qh[sel] = (qh[sel] + 1) % QD;
				if (n > 1) cov_lowpop = cov_lowpop + 1;
				qc[sel] = qc[sel] - 1;
				popped  = popped + 1;
				got[sel] = got[sel] + 1;
			end
			if (cl) begin
				mv = (sel >= 0);
				if (sel >= 0) md = pcell;
			end
			if (in_valid && !exp_drop) begin
				tail = (qh[icl] + qc[icl]) % QD;
				expq[icl*QD + tail] = in_data;
				qc[icl] = qc[icl] + 1;
				accepted = accepted + 1;
			end
			if (in_valid && exp_drop) dropped = dropped + 1;
		end
	endtask

	task do_reset;
		begin
			for (c = 0; c < CLASSES; c = c + 1) begin
				flushed = flushed + qc[c];
				qh[c] = 0;
				qc[c] = 0;
			end
			rst_n = 1'b0;
			mv = 0;
			dknown = 0;
			dcur = 0;
			dcredit = 0;
			in_valid = 1'b0;
			out_ready = 1'b0;
			repeat (2) @(posedge clk);
			#1 rst_n = 1'b1;
			cov_reset = cov_reset + 1;
		end
	endtask

	initial begin
		clk = 0; rst_n = 0; in_valid = 0; in_data = 0;
		seed = SEED; errors = 0; cycle = 0;
		injected = 0; accepted = 0; dropped = 0; popped = 0; flushed = 0;
		cov_multi = 0; cov_drop = 0; cov_idle = 0; cov_reset = 0;
		mv = 0; md = 0; cov_hold = 0;
		dknown = 0; dcur = 0; dcredit = 0;
		cov_preempt = 0; cov_drrpop = 0; cov_drrmulti = 0; cov_drrcont = 0; cov_drrexp = 0; cov_drrmove = 0;
		mode = 0; p_valid = 50; p_ready = 100; out_ready = 1; cov_stall = 0; cov_lowpop = 0;
		for (c = 0; c < CLASSES; c = c + 1) begin
			qh[c] = 0; qc[c] = 0; got[c] = 0;
		end
		repeat (3) @(posedge clk);
		#1 rst_n = 1'b1;

		for (cycle = 0; cycle < CYCLES; cycle = cycle + 1) begin
			if (cycle % 5000 == 0) begin
				mode    = (cycle / 5000) % 6;
				p_valid = (((cycle / 20000) % 3) == 0) ? 100 : (((cycle / 20000) % 3) == 1) ? 50 : 10;
				case ((cycle / 1250) % 5)
					0: p_ready = 100;
					1: p_ready = 60;
					2: p_ready = 30;
					3: p_ready = 5;
					default: p_ready = 0;
				endcase
			end
			if (cycle == CYCLES / 2) begin
				#1 do_reset;
			end
			@(posedge clk);
			#1 drive;
			#4 check_and_step;
		end

		for (c = 0; c < CLASSES; c = c + 1) flushed = flushed + qc[c];

		$display("injected=%0d accepted=%0d dropped=%0d popped=%0d flushed_by_reset=%0d", injected, accepted, dropped, popped, flushed);
		$display("coverage: idle=%0d multi_class_waiting=%0d drops=%0d stalled_with_data=%0d pops_that_chose_among_2plus=%0d resets=%0d", cov_idle, cov_multi, cov_drop, cov_stall, cov_lowpop, cov_reset);
		if (accepted != popped + flushed) begin
			errors = errors + 1;
			$display("FAIL: accepted (%0d) != popped (%0d) + flushed (%0d)", accepted, popped, flushed);
		end
		for (c = 0; c < CLASSES; c = c + 1) $display("class %0d popped %0d", c, got[c]);
		$display("scheduler coverage: strict_preempts_drr=%0d drr_pops=%0d drr_pops_with_other_drr_waiting=%0d drr_continue=%0d drr_credit_expired=%0d drr_moved_because_empty=%0d", cov_preempt, cov_drrpop, cov_drrmulti, cov_drrcont, cov_drrexp, cov_drrmove);
		if ((DC > 0 && (cov_drrpop == 0 || cov_drrexp == 0)) || (DC > 1 && (cov_drrmulti == 0 || cov_drrmove == 0)) || (DC > 0 && NUM_STRICT > 0 && cov_preempt == 0)) begin
			errors = errors + 1;
			$display("FAIL: scheduler corner case never exercised");
		end
		if (cov_hold == 0) begin
			errors = errors + 1;
			$display("FAIL: output register never held a cell against out_ready low");
		end
		if (cov_multi == 0 || cov_drop == 0 || cov_stall == 0 || cov_lowpop == 0) begin
			errors = errors + 1;
			$display("FAIL: corner case never exercised (multi=%0d drop=%0d stall=%0d prio_pops=%0d)", cov_multi, cov_drop, cov_stall, cov_lowpop);
		end
		if (errors == 0) $display("PASS: %0d cycles, 0 errors (LSB_HIGH=%0d)", CYCLES, LSB_HIGH);
		else             $display("FAIL: %0d errors in %0d cycles (LSB_HIGH=%0d)", errors, CYCLES, LSB_HIGH);
		$finish;
	end
endmodule
