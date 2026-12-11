verilator --binary -j 0 -Wall ../rtl/egress_queues.v ../rtl/sync_fifo.v ../tb/tb_egress_queues.v \
	--top tb_egress_queues --timing --CFLAGS "-std=c++20" \
	--trace

cd obj_dir || { echo "obj_dir not found"; exit 1; }
make -f Vtb_egress_queues.mk Vtb_egress_queues || { echo "Compilation failed"; exit 1; }
./Vtb_egress_queues || { echo "Simulation failed";  exit 1; }
