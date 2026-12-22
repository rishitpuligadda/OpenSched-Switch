module tb_switch_top;
	parameter N            = 4;
	parameter WIDTH        = 32;
	parameter DEPTH        = 8;
	parameter CLASSES      = 8;
	parameter LSB_HIGH     = 1;
	parameter EGRESS_DEPTH = 8;
	parameter CYCLES       = 60000;
	parameter SEED         = 1;

	localparam AW   = $clog2(N);
	localparam CW   = $clog2(CLASSES);
	localparam SEQW = WIDTH - CW - 2*AW;
	localparam NF   = N * N * CLASSES;

	reg                  clk;
	reg                  rst_n;
	reg  [N-1:0]         in_valid;
	reg  [N*AW-1:0]      in_dst;
	reg  [N*WIDTH-1:0]   in_data;
	reg  [N-1:0]         out_ready;
	wire [N-1:0]         overflow;
	wire [N-1:0]         out_valid;
	wire [N*WIDTH-1:0]   out_data;
	wire [N-1:0]         drop;
	wire [N*CLASSES-1:0] ne;

	switch_top #(
		.N            (N),
		.WIDTH        (WIDTH),
		.DEPTH        (DEPTH),
		.CLASSES      (CLASSES),
		.LSB_HIGH     (LSB_HIGH),
		.EGRESS_DEPTH (EGRESS_DEPTH)
	) dut (
		.clk       (clk),
		.rst_n     (rst_n),
		.in_valid  (in_valid),
		.in_dst    (in_dst),
		.in_data   (in_data),
		.out_ready (out_ready),
		.overflow  (overflow),
		.out_valid (out_valid),
		.out_data  (out_data),
		.drop      (drop)
	);

	genvar g;
	generate
		for (g = 0; g < N; g = g + 1) begin : g_ne
			assign ne[g*CLASSES +: CLASSES] = dut.egress_out[g].u_egress.class_nonempty;
		end
	endgenerate

	always #5 clk = ~clk;

	integer flowseq  [0:NF-1];
	integer lastseq  [0:NF-1];
	integer seed;
	integer cycle;
	integer errors;
	integer accepted, ovf, egdrop, delivered;
	integer cov_stall, cov_prio, cov_egdrop, cov_ovf, cov_multi;
	integer dstmode, clsmode, p_valid, p_ready;
	integer i, j, k, f, sel, nset;
	integer ph;
	reg [31:0] r;
	reg [WIDTH-1:0] cw;
	reg [CW-1:0]    ccls;
	reg [AW-1:0]    csrc, cdst;
	integer         cseq;
	reg [CLASSES-1:0] nev;
	reg exp_valid;
	reg [AW-1:0] d;
	reg [CW-1:0] c;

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
		input integer who;
		begin
			errors = errors + 1;
			if (errors <= 15)
				$display("FAIL cycle %0d: %0s (port %0d) | out_valid=%b out_ready=%b", cycle, what, who, out_valid, out_ready);
		end
	endtask

	task drive;
		begin
			for (i = 0; i < N; i = i + 1) begin
				in_valid[i] = (rnd(100) < p_valid);
				case (dstmode)
					0: d = rnd(N);
					1: d = 0;
					2: d = (i + 1) % N;
					default: d = (rnd(4) == 0) ? rnd(N) : N - 1;
				endcase
				case (clsmode)
					0: c = rnd(CLASSES);
					1: c = (rnd(10) == 0) ? 0 : CLASSES - 1;
					default: c = rnd(2);
				endcase
				f = (i * N + d) * CLASSES + c;
				cw = {WIDTH{1'b0}};
				cw[CW-1:0]              = c;
				cw[CW +: AW]            = i;
				cw[CW+AW +: AW]         = d;
				cw[CW+2*AW +: SEQW]     = flowseq[f];
				if (in_valid[i]) flowseq[f] = flowseq[f] + 1;
				in_dst[i*AW +: AW]        = d;
				in_data[i*WIDTH +: WIDTH] = cw;
			end
			for (j = 0; j < N; j = j + 1)
				out_ready[j] = (rnd(100) < p_ready);
		end
	endtask

	task check;
		begin
			for (i = 0; i < N; i = i + 1)
				if (in_valid[i]) begin
					if (overflow[i]) begin
						ovf = ovf + 1;
						cov_ovf = cov_ovf + 1;
					end
					else accepted = accepted + 1;
				end
			for (j = 0; j < N; j = j + 1) begin
				nev = ne[j*CLASSES +: CLASSES];
				nset = 0;
				sel  = -1;
				for (k = 0; k < CLASSES; k = k + 1)
					if (nev[k]) begin
						nset = nset + 1;
						if (LSB_HIGH) begin
							if (sel < 0) sel = k;
						end
						else sel = k;
					end
				if (nset > 1) cov_multi = cov_multi + 1;
				exp_valid = out_ready[j] && (nset > 0);
				if (out_valid[j] !== exp_valid) report("out_valid mismatch", j);
				if (out_ready[j] === 1'b0 && nset > 0) cov_stall = cov_stall + 1;
				if (drop[j] === 1'b1) begin
					egdrop = egdrop + 1;
					cov_egdrop = cov_egdrop + 1;
				end
				cw = out_data[j*WIDTH +: WIDTH];
				if (!exp_valid) begin
					if (out_data[j*WIDTH +: WIDTH] !== {WIDTH{1'b0}}) report("out_data not 0 when no cell leaves", j);
				end
				else begin
					ccls = cw[CW-1:0];
					csrc = cw[CW +: AW];
					cdst = cw[CW+AW +: AW];
					cseq = cw[CW+2*AW +: SEQW];
					if (ccls !== sel) report("wrong class left first (priority violated)", j);
					else if (nset > 1) cov_prio = cov_prio + 1;
					if (cdst !== j) report("cell came out of the wrong output port", j);
					else begin
						f = (csrc * N + cdst) * CLASSES + ccls;
						if (cseq <= lastseq[f]) report("cell reordered or duplicated within its flow", j);
						if (cseq >= flowseq[f]) report("cell was never injected", j);
						lastseq[f] = cseq;
						delivered = delivered + 1;
					end
				end
			end
		end
	endtask

	task run_cycles;
		input integer n;
		integer t;
		begin
			for (t = 0; t < n; t = t + 1) begin
				@(posedge clk);
				#1 drive;
				#4 check;
				cycle = cycle + 1;
			end
		end
	endtask

	task drain;
		integer t;
		begin
			p_valid = 0;
			p_ready = 100;
			run_cycles(3000);
		end
	endtask

	task conserve;
		input [127:0] tag;
		begin
			if (|ne) begin
				errors = errors + 1;
				$display("FAIL %0s: egress queues not empty after drain", tag);
			end
			if (accepted != delivered + egdrop) begin
				errors = errors + 1;
				$display("FAIL %0s: accepted (%0d) != delivered (%0d) + egress_drops (%0d)", tag, accepted, delivered, egdrop);
			end
		end
	endtask

	task clear_counts;
		begin
			accepted = 0; ovf = 0; egdrop = 0; delivered = 0;
		end
	endtask

	initial begin
		clk = 0; rst_n = 0; in_valid = 0; in_dst = 0; in_data = 0; out_ready = 0;
		seed = SEED; errors = 0; cycle = 0;
		clear_counts;
		cov_stall = 0; cov_prio = 0; cov_egdrop = 0; cov_ovf = 0; cov_multi = 0;
		dstmode = 0; clsmode = 0; p_valid = 50; p_ready = 100;
		for (f = 0; f < NF; f = f + 1) begin
			flowseq[f] = 0;
			lastseq[f] = -1;
		end
		if (SEQW < 20) begin
			$display("FAIL: WIDTH too small (need WIDTH >= %0d)", CW + 2*AW + 20);
			$finish;
		end
		repeat (3) @(posedge clk);
		#1 rst_n = 1'b1;

		for (ph = 0; ph < CYCLES / 700; ph = ph + 1) begin
			dstmode = (ph / 3) % 4;
			clsmode = (ph / 12) % 3;
			p_valid = (ph % 2) ? 100 : 60;
			case (ph % 4)
				0: p_ready = 100;
				1: p_ready = 50;
				2: p_ready = 15;
				default: p_ready = 0;
			endcase
			run_cycles(700);
		end
		drain;
		conserve("before reset");

		dstmode = 1; clsmode = 0; p_valid = 100; p_ready = 0;
		run_cycles(1500);
		in_valid = 0;
		#1 rst_n = 1'b0;
		repeat (3) begin
			@(posedge clk);
			#1;
			out_ready = {N{1'b1}};
			#3;
			if (|out_valid) report("out_valid during reset", 0);
		end
		#1 rst_n = 1'b1;
		for (f = 0; f < NF; f = f + 1) lastseq[f] = flowseq[f] - 1;
		clear_counts;
		@(posedge clk);
		#4;
		if (|ne) begin
			errors = errors + 1;
			$display("FAIL: egress queues not empty after reset");
		end
		p_valid = 60; p_ready = 40; dstmode = 0; clsmode = 0;
		run_cycles(4000);
		drain;
		conserve("after reset");

		$display("accepted(last segment)=%0d delivered=%0d egress_drops=%0d voq_overflow_in_segment=%0d", accepted, delivered, egdrop, ovf);
		$display("coverage: voq_overflow=%0d egress_drops=%0d stalled_with_data=%0d multi_class_waiting=%0d priority_decisions=%0d", cov_ovf, cov_egdrop, cov_stall, cov_multi, cov_prio);
		if (cov_ovf == 0 || cov_egdrop == 0 || cov_stall == 0 || cov_multi == 0 || cov_prio == 0) begin
			errors = errors + 1;
			$display("FAIL: corner case never exercised");
		end
		if (errors == 0) $display("PASS: %0d cycles, 0 errors (N=%0d WIDTH=%0d LSB_HIGH=%0d)", cycle, N, WIDTH, LSB_HIGH);
		else             $display("FAIL: %0d errors in %0d cycles (N=%0d WIDTH=%0d LSB_HIGH=%0d)", errors, cycle, N, WIDTH, LSB_HIGH);
		$finish;
	end
endmodule
