# 200 MHz (5.0 ns) target clock
if {[llength [get_ports -quiet clk]] > 0} {
    create_clock -name clk -period 4.0 [get_ports clk]
    set_clock_uncertainty 0.25 [get_clocks clk]

    set clk_port [lindex [get_ports -quiet clk] 0]
    set non_clk_inputs [lsearch -inline -all -not -exact [all_inputs] $clk_port]
    if {[llength $non_clk_inputs] > 0} {
        set_input_delay 0.8 -clock clk $non_clk_inputs
    }
    set_output_delay 0.8 -clock clk [all_outputs]
} else {
    # Fallback for purely combinational blocks
    create_clock -name vclk -period 5.0
    set non_clk_inputs [all_inputs]
    if {[llength $non_clk_inputs] > 0} {
        set_input_delay 1.0 -clock vclk $non_clk_inputs
    }
    set_output_delay 1.0 -clock vclk [all_outputs]
}

# Sky130 input drive and 30 fF output load
if {[llength $non_clk_inputs] > 0} {
    set_driving_cell -lib_cell sky130_fd_sc_hd__buf_2 -pin X $non_clk_inputs
}
set_load 0.03 [all_outputs]

# Ignore async reset recovery/removal during synthesis STA
if {[llength [get_ports -quiet rst_n]] > 0} {
    set_false_path -from [get_ports rst_n]
}
