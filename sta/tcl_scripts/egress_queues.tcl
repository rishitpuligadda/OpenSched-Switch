set script_dir [file dirname [file normalize [info script]]]
set sta_dir    [file dirname $script_dir]
set repo_dir   [file dirname $sta_dir]

set TOP_MODULE "egress_queues"
set NETLIST    "$repo_dir/synthesis/netlist/post_synth_egress_queues.v"
set SDC_FILE   "$sta_dir/common.sdc"
set RPT_DIR    "$sta_dir/reports"
set SETUP_RPT  "$RPT_DIR/${TOP_MODULE}_setup_200Mhz.rpt"
set HOLD_RPT   "$RPT_DIR/${TOP_MODULE}_hold_200Mhz.rpt"

# Execute each PVT corner in a clean OpenSTA pass
if {![info exists ::env(STA_CORNER)]} {
    file mkdir $RPT_DIR
    close [open $SETUP_RPT w]
    close [open $HOLD_RPT w]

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
    exec cat $SETUP_RPT $HOLD_RPT >@ stdout
    exit 0
}

set corner $::env(STA_CORNER)
read_liberty $::env(STA_LIB)
read_verilog $NETLIST
link_design $TOP_MODULE
read_sdc $SDC_FILE

if {$corner eq "ss"} {
    set f [open $SETUP_RPT a]
    puts $f "==================== \[SS: 100C, 1.60V\] Worst-Case Setup ===================="
    close $f
    report_checks -path_delay max -fields {slew cap input_pins net} -digits 3 >> $SETUP_RPT
    report_wns -max >> $SETUP_RPT
    report_tns -max >> $SETUP_RPT
} elseif {$corner eq "tt"} {
    set f [open $SETUP_RPT a]
    puts $f "\n==================== \[TT: 25C, 1.80V\] Nominal Setup ======================="
    close $f
    report_checks -path_delay max -fields {slew cap input_pins net} -digits 3 >> $SETUP_RPT
    report_wns -max >> $SETUP_RPT
    report_tns -max >> $SETUP_RPT
} elseif {$corner eq "ff"} {
    set f [open $HOLD_RPT a]
    puts $f "==================== \[FF: -40C, 1.95V\] Worst-Case Hold ===================="
    close $f
    report_checks -path_delay min -fields {slew cap input_pins net} -digits 3 >> $HOLD_RPT
    report_wns -min >> $HOLD_RPT
    report_tns -min >> $HOLD_RPT
}
