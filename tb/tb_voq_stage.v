module tb_voq_stage;

    parameter N          = 4;
    parameter WIDTH      = 16;
    parameter DEPTH      = 8;
    parameter CYCLES     = 100000;
    parameter SEED       = 7;
    parameter MAX_PRINTS = 20;

    localparam AW = $clog2(N);

    reg              clk;
    reg              rst_n;
    reg              in_valid;
    reg  [AW-1:0]    in_dst;
    reg  [WIDTH-1:0] in_data;
    reg  [N-1:0]     deq;

    wire [N-1:0]     req;
    wire [WIDTH-1:0] deq_data;
    wire             overflow;

    voq_stage #(
        .N     (N),
        .WIDTH (WIDTH),
        .DEPTH (DEPTH)
    ) dut (
        .clk      (clk),
        .rst_n    (rst_n),
        .in_valid (in_valid),
        .in_dst   (in_dst),
        .in_data  (in_data),
        .deq      (deq),
        .req      (req),
        .deq_data (deq_data),
        .overflow (overflow)
    );

    always #5 clk = ~clk;

    reg [WIDTH-1:0] mq     [0:N*DEPTH-1];
    integer         qhead  [0:N-1];
    integer         qcount [0:N-1];

    integer errors;
    integer cycle;
    integer seed;
    integer p_in;
    integer p_deq;
    integer p_hot;
    integer p_illegal;
    reg [AW-1:0] hot;
    integer ridx;
    reg [31:0] rword;

    integer cov_ovf;
    integer cov_same;
    integer cov_diff;
    integer cov_last;
    integer cov_arr_empty;
    integer cov_illegal;
    integer cov_pop_full;
    integer cov_reset;

    function integer rnd(input integer m);
        begin
            rnd = ($random(seed) & 32'h7fffffff) % m;
        end
    endfunction

    task report_error(input [8*40-1:0] what);
        begin
            errors = errors + 1;
            if (errors <= MAX_PRINTS)
                $display("FAIL cycle %0d: %0s | in_valid=%b in_dst=%0d deq=%b | dut req=%b deq_data=%0h overflow=%b",
                         cycle, what, in_valid, in_dst, deq, req, deq_data, overflow);
        end
    endtask

    task reset_model;
        integer q;
        begin
            for (q = 0; q < N; q = q + 1) begin
                qhead[q]  = 0;
                qcount[q] = 0;
            end
        end
    endtask

    task check_outputs;
        integer     q;
        integer     tgt;
        reg [N-1:0] exp_req;
        reg [WIDTH-1:0] exp_data;
        reg         exp_ovf;
        reg         check_data;
        begin
            exp_req = {N{1'b0}};
            tgt     = -1;
            for (q = 0; q < N; q = q + 1) begin
                exp_req[q] = (qcount[q] > 0);
                if (deq[q]) tgt = q;
            end
            exp_ovf    = in_valid && (qcount[in_dst] == DEPTH);
            exp_data   = {WIDTH{1'b0}};
            check_data = 1'b1;
            if (tgt >= 0) begin
                if (qcount[tgt] > 0) exp_data = mq[tgt*DEPTH + qhead[tgt]];
                else                 check_data = 1'b0;
            end

            if (req !== exp_req)                       report_error("req mismatch");
            if (overflow !== exp_ovf)                  report_error("overflow mismatch");
            if (check_data && deq_data !== exp_data)   report_error("deq_data mismatch");
        end
    endtask

    task update_model;
        integer tgt;
        integer q;
        integer tail;
        reg     acc;
        reg     pop;
        begin
            tgt = -1;
            for (q = 0; q < N; q = q + 1)
                if (deq[q]) tgt = q;

            pop = (tgt >= 0) && (qcount[tgt] > 0);
            acc = in_valid && (qcount[in_dst] < DEPTH);

            if (in_valid && qcount[in_dst] == DEPTH)      cov_ovf       = cov_ovf + 1;
            if (acc && qcount[in_dst] == 0)               cov_arr_empty = cov_arr_empty + 1;
            if (tgt >= 0 && qcount[tgt] == 0)             cov_illegal   = cov_illegal + 1;
            if (pop && qcount[tgt] == 1)                  cov_last      = cov_last + 1;
            if (pop && qcount[tgt] == DEPTH)              cov_pop_full  = cov_pop_full + 1;
            if (acc && pop && {{(32-AW){1'b0}}, in_dst} == tgt)              cov_same      = cov_same + 1;
            if (acc && pop && {{(32-AW){1'b0}}, in_dst} != tgt)              cov_diff      = cov_diff + 1;

            if (acc) begin
                tail = (qhead[in_dst] + qcount[in_dst]) % DEPTH;
                mq[in_dst*DEPTH + tail] = in_data;
            end
            if (pop) qhead[tgt] = (qhead[tgt] + 1) % DEPTH;
            if (acc) qcount[in_dst] = qcount[in_dst] + 1;
            if (pop) qcount[tgt]    = qcount[tgt] - 1;
        end
    endtask

    task drive_random;
        integer start;
        integer tgt;
        integer q;
        begin
            in_valid = (rnd(100) < p_in);
            if (rnd(100) < p_hot) in_dst = hot;
            else begin
                ridx   = rnd(N);
                in_dst = ridx[AW-1:0];
            end
            rword   = $random(seed);
            in_data = rword[WIDTH-1:0];

            deq   = {N{1'b0}};
            start = rnd(N);
            tgt   = -1;
            for (q = 0; q < N; q = q + 1)
                if (tgt < 0 && qcount[(start + q) % N] > 0)
                    tgt = (start + q) % N;
            if (rnd(100) < p_illegal) tgt = start;
            if (tgt >= 0 && rnd(100) < p_deq) deq[tgt] = 1'b1;
        end
    endtask

    task run_cycle;
        begin
            @(negedge clk);
            drive_random;
            #1;
            check_outputs;
            update_model;
            cycle = cycle + 1;
        end
    endtask

    task phase(input integer n, input integer pi, input integer pd, input integer ph);
        integer k;
        begin
            p_in  = pi;
            p_deq = pd;
            p_hot = ph;
            ridx  = rnd(N);
            hot   = ridx[AW-1:0];
            for (k = 0; k < n; k = k + 1) run_cycle;
        end
    endtask

    task async_reset_test;
        begin
            @(negedge clk);
            in_valid = 1'b0;
            deq      = {N{1'b0}};
            #2;
            rst_n = 1'b0;
            #1;
            reset_model;
            cov_reset = cov_reset + 1;
            check_outputs;
            #6;
            check_outputs;
            @(negedge clk);
            rst_n = 1'b1;
        end
    endtask

    integer i;
    initial begin
        clk           = 1'b0;
        rst_n         = 1'b0;
        in_valid      = 1'b0;
        in_dst        = {AW{1'b0}};
        in_data       = {WIDTH{1'b0}};
        deq           = {N{1'b0}};
        errors        = 0;
        cycle         = 0;
        seed          = SEED;
        p_in          = 50;
        p_deq         = 50;
        p_hot         = 0;
        p_illegal     = 3;
        hot           = {AW{1'b0}};
        cov_ovf       = 0;
        cov_same      = 0;
        cov_diff      = 0;
        cov_last      = 0;
        cov_arr_empty = 0;
        cov_illegal   = 0;
        cov_pop_full  = 0;
        cov_reset     = 0;
        reset_model;

        #23;
        check_outputs;
        @(negedge clk);
        rst_n = 1'b1;

        for (i = 0; i < CYCLES / 1000; i = i + 1) begin
            phase(150,  90,  20,  0);
            phase(150,  20,  90,  0);
            phase(200,  60,  60,  0);
            phase(150, 100,  30, 90);
            phase(150,  30, 100, 50);
            phase(100, 100, 100,  0);
            phase(100,  70,  50, 20);
            if (i == (CYCLES / 2000)) async_reset_test;
        end

        $display("coverage: overflow=%0d arrival_to_empty=%0d illegal_pop=%0d pop_last=%0d pop_from_full=%0d arrival+pop_same_voq=%0d arrival+pop_other_voq=%0d resets=%0d",
                 cov_ovf, cov_arr_empty, cov_illegal, cov_last, cov_pop_full,
                 cov_same, cov_diff, cov_reset);

        if (cov_ovf == 0 || cov_arr_empty == 0 || cov_illegal == 0 ||
            cov_last == 0 || cov_pop_full == 0 || cov_same == 0 ||
            cov_diff == 0 || cov_reset == 0) begin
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
