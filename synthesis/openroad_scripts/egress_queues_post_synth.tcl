read_lef -tech /foss/pdks/sky130A/libs.ref/sky130_fd_sc_hd/techlef/sky130_fd_sc_hd__nom.tlef
read_lef -library /foss/pdks/sky130A/libs.ref/sky130_fd_sc_hd/lef/sky130_fd_sc_hd.lef

read_liberty /foss/designs/libs/sky130_ss.lib
read_verilog ../netlist/synth_egress_queues.v
link_design egress_queues
read_sdc ../../sta/test.sdc 

set_wire_rc -signal -layer met2
set_wire_rc -clock -layer met3
set_dont_use {*_0 *lpflow*}

repair_design
repair_timing -setup
write_verilog ../netlist/post_synth_egress_queues.v
