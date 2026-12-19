verilator --binary -j 0 -Wall ../rtl/priority_picker.v ../tb/tb_priority_picker.v \
	--top tb_priority_picker --timing --CFLAGS "-std=c++20" \
	--trace

cd obj_dir || { echo "obj_dir not found"; exit 1; }
make -f Vtb_priority_picker.mk Vtb_priority_picker || { echo "Compilation failed"; exit 1; }
./Vtb_priority_picker || { echo "Simulation failed";  exit 1; }
