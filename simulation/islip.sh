verilator --binary -j 0 -Wall ../rtl/islip_sched.v ../rtl/rr_arbiter.v ../tb/tb_islip_sched.v \
	--top tb_islip_sched --timing --CFLAGS "-std=c++20" \
	--trace

cd obj_dir || { echo "obj_dir not found"; exit 1; }
make -f Vtb_islip_sched.mk Vtb_islip_sched || { echo "Compilation failed"; exit 1; }
./Vtb_islip_sched || { echo "Simulation failed";  exit 1; }
