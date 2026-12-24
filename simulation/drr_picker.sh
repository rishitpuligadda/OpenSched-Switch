verilator --binary -j 0 -Wall ../rtl/drr_picker.v ../tb/tb_drr_picker.v \
	--top tb_drr_picker --timing --CFLAGS "-std=c++20" \
	--trace

cd obj_dir || { echo "obj_dir not found"; exit 1; }
make -f Vtb_drr_picker.mk Vtb_drr_picker || { echo "Compilation failed"; exit 1; }
./Vtb_drr_picker || { echo "Simulation failed";  exit 1; }
