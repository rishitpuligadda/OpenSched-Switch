module tb_priority_picker;
	parameter CLASSES  = 8;
	parameter LSB_HIGH = 0;
	parameter RANDOM   = 0;

	reg  [CLASSES-1:0] in;
	wire [CLASSES-1:0] class_pop;

	priority_picker #(
		.CLASSES  (CLASSES),
		.LSB_HIGH (LSB_HIGH)
	) dut (
		.class_pop (class_pop),
		.in        (in)
	);

	integer errors;
	integer checks;
	integer seed;
	integer n;
	integer k;
	integer w;
	reg [CLASSES-1:0] exp;
	reg [31:0] r;

	task check;
		begin
			#1;
			exp = {CLASSES{1'b0}};
			if (LSB_HIGH) begin
				for (k = CLASSES - 1; k >= 0; k = k - 1)
					if (in[k]) exp = {CLASSES{1'b0}} | (1 << k);
			end
			else begin
				for (k = 0; k < CLASSES; k = k + 1)
					if (in[k]) exp = {CLASSES{1'b0}} | (1 << k);
			end
			checks = checks + 1;
			if (class_pop !== exp) begin
				errors = errors + 1;
				if (errors < 10)
					$display("FAIL in=%b got=%b expected=%b", in, class_pop, exp);
			end
			if (in != 0 && ((class_pop & (class_pop - 1)) != 0 || class_pop == 0)) begin
				errors = errors + 1;
				if (errors < 10) $display("FAIL not one-hot in=%b got=%b", in, class_pop);
			end
			if (in == 0 && class_pop !== 0) begin
				errors = errors + 1;
				if (errors < 10) $display("FAIL nonzero for empty input got=%b", class_pop);
			end
		end
	endtask

	initial begin
		errors = 0;
		checks = 0;
		seed   = 7;
		if (!RANDOM) begin
			for (n = 0; n < (1 << CLASSES); n = n + 1) begin
				in = n;
				check;
			end
		end
		else begin
			for (n = 0; n < 200000; n = n + 1) begin
				r  = $random(seed);
				in = r[CLASSES-1:0];
				w  = $random(seed);
				if (w[1:0] == 0) in = in & ($random(seed));
				if (w[3:2] == 0) in = in & ($random(seed)) & ($random(seed));
				check;
			end
		end
		if (errors == 0) $display("PASS: %0d checks, 0 errors (CLASSES=%0d LSB_HIGH=%0d)", checks, CLASSES, LSB_HIGH);
		else             $display("FAIL: %0d errors in %0d checks (CLASSES=%0d LSB_HIGH=%0d)", errors, checks, CLASSES, LSB_HIGH);
		$finish;
	end
endmodule
