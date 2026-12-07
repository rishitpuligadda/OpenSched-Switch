set script_dir [file dirname [file normalize [info script]]]
set sta_dir    [file dirname $script_dir]
set repo_dir   [file dirname $sta_dir]

set TOP_MODULE "islip_sched"
set NETLIST    "$repo_dir/synthesis/netlist/synth_islip_sched.v"
set SDC_FILE   "$sta_dir/common.sdc"

# Execute each PVT corner in a clean OpenSTA pass
if {![info exists ::env(STA_CORNER)]} {
    set corners {
        ss /foss/designs/libs/sky130_ss.lib
        tt /foss/designs/libs/sky130_tt.lib
        ff /foss/designs/libs/sky130_ff.lib
    }
    foreach {corner lib} $corners {
        set ::env(STA_CORNER) $corner
        set ::env(STA_LIB)    $lib
        exec sta -exit [info script] >@ stdout 2>@ stderr
    }
    exit 0
}

set corner $::env(STA_CORNER)
read_liberty $::env(STA_LIB)
read_verilog $NETLIST
link_design $TOP_MODULE
read_sdc $SDC_FILE

if {$corner eq "ss"} {
    puts "\n==================== \[SS: 100C, 1.60V\] Worst-Case Setup ===================="
    report_checks -path_delay max -fields {slew cap input_pins net} -digits 3
    report_wns -max
    report_tns -max
} elseif {$corner eq "tt"} {
    puts "\n==================== \[TT: 25C, 1.80V\] Nominal Setup ======================="
    report_checks -path_delay max -digits 3
    report_wns -max
    report_tns -max
} elseif {$corner eq "ff"} {
    puts "\n==================== \[FF: -40C, 1.95V\] Worst-Case Hold ===================="
    report_checks -path_delay min -digits 3
    report_wns -min
    report_tns -min
}
