verilator --binary -j 0 -Wall ../rtl/priority_picker.v ../rtl/egress_queues.v ../tb/tb_egress_top.v ../rtl/egress_top.v ../rtl/sync_fifo.v ../rtl/drr_picker.v \
	--top tb_egress_top --timing --CFLAGS "-std=c++20" \
	--trace

cd obj_dir || { echo "obj_dir not found"; exit 1; }
make -f Vtb_egress_top.mk Vtb_egress_top || { echo "Compilation failed"; exit 1; }
./Vtb_egress_top || { echo "Simulation failed";  exit 1; }
