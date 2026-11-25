verilator --binary -j 0 -Wall ../rtl/voq_stage.v ../rtl/sync_fifo.v ../tb/tb_voq_stage.v \
	--top tb_voq_stage --timing --CFLAGS "-std=c++20" \
	--trace

cd obj_dir || { echo "obj_dir not found"; exit 1; }
make -f Vtb_voq_stage.mk Vtb_voq_stage || { echo "Compilation failed"; exit 1; }
./Vtb_voq_stage || { echo "Simulation failed";  exit 1; }
