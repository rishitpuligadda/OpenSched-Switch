read_liberty /foss/designs/sky130.lib
read_verilog ../../synthesis/netlist/synth_voq_stage.v
link_design voq_stage
read_sdc ../common.sdc
puts "setup ---------------------------------"
report_checks -path_delay max -fields {slew cap input_pins nets fanout} -digits 3 > ../reports/voq_stage_setup_200Mhz.rpt
puts [exec cat ../reports/voq_stage_setup_200Mhz.rpt]
puts "hold ----------------------------------"
report_checks -path_delay min -fields {slew cap input_pins nets fanout} -digits 3 > ../reports/voq_stage_hold_200Mhz.rpt
puts [exec cat ../reports/voq_stage_hold_200Mhz.rpt]
puts "summary -------------------------------"
report_wns
report_tns
