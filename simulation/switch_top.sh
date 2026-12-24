verilator --binary -j 0 -Wall ../rtl/islip_sched.v ../rtl/switch_top.v ../tb/tb_switch_top.v ../rtl/voq_stage.v ../rtl/rr_arbiter.v ../rtl/sync_fifo.v ../rtl/crossbar.v ../rtl/egress_top.v ../rtl/priority_picker.v ../rtl/egress_queues.v ../rtl/drr_picker.v \
	--top tb_switch_top --timing --CFLAGS "-std=c++20" \
	--trace

cd obj_dir || { echo "obj_dir not found"; exit 1; }
make -f Vtb_switch_top.mk Vtb_switch_top || { echo "Compilation failed"; exit 1; }
./Vtb_switch_top || { echo "Simulation failed";  exit 1; }
