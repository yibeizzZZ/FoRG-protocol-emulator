# Timing-only sweep of the frozen route. Does not write a database.
set corner $env(STA_CORNER)
set period $env(STA_PERIOD)
set odb $env(STA_ODB)
set spef $env(STA_SPEF)
set sdc $env(STA_SDC)
set stdlib $env(STA_STDCELL_LIB)
set sramlib $env(STA_SRAM_LIB)

read_db $odb
define_corners $corner
read_liberty -corner $corner $stdlib
read_liberty -corner $corner $sramlib
read_spef -corner $corner $spef
read_sdc $sdc

set setup [worst_slack -max]
set hold [worst_slack -min]
set tns [total_negative_slack -max]
set htns [total_negative_slack -min]

set setup_paths [find_timing_paths -unique_paths_to_endpoint -path_delay max -slack_max 0 -group_path_count 200000]
set hold_paths [find_timing_paths -unique_paths_to_endpoint -path_delay min -slack_max 0 -group_path_count 200000]
set setup_n [llength $setup_paths]
set hold_n [llength $hold_paths]

set r2r [find_timing_paths -path_delay max -from [all_registers] -to [all_registers] -group_path_count 1]
set r2r_slack none
if { [llength $r2r] } {
    set r2r_slack [get_property [lindex $r2r 0] slack]
}
set r2rh [find_timing_paths -path_delay min -from [all_registers] -to [all_registers] -group_path_count 1]
set r2r_hold none
if { [llength $r2rh] } {
    set r2r_hold [get_property [lindex $r2rh 0] slack]
}

set top [lindex [find_timing_paths -path_delay max -group_path_count 1] 0]
set start_name none
set end_name none
set crosses none
if { $top != "" } {
    set start_pin [get_property $top startpoint]
    set end_pin [get_property $top endpoint]
    set start_name [get_full_name $start_pin]
    set end_name [get_full_name $end_pin]
    set blob "$start_name $end_name"
    if { ![catch {set pts [get_property $top points]}] } {
        foreach pt $pts {
            if { ![catch {set pin [get_property $pt pin]}] } {
                if { ![catch {append blob " [get_full_name $pin]"}] } {}
            }
        }
    }
    set tags {}
    if { [string match *u_look* $blob] } { lappend tags lookup }
    if { [string match *u_e0* $blob] || [string match *u_e1* $blob] } { lappend tags engine }
    if { [string match *u_macro* $blob] } { lappend tags sram }
    if { [llength $tags] == 0 } { lappend tags io_or_other }
    set crosses [join $tags ,]
}

set unconstrained_n na
if { ![catch {set upaths [find_timing_paths -unconstrained -group_path_count 100000]} err] } {
    set unconstrained_n [llength $upaths]
}

puts "RESULT corner=$corner period=$period setup=$setup hold=$hold tns=$tns htns=$htns setup_endpoints=$setup_n hold_endpoints=$hold_n unconstrained=$unconstrained_n r2r_setup=$r2r_slack r2r_hold=$r2r_hold start=$start_name end=$end_name crosses=$crosses"
flush stdout
puts "UNCONSTRAINED_BEGIN"
if { [catch {check_setup -unconstrained_endpoints -no_input_delay -multiple_clock -no_clock -loops -generated_clocks} msg] } {
    puts "check_setup failed: $msg"
}
puts "UNCONSTRAINED_END"
