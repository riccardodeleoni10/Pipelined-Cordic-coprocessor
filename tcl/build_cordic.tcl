set TOP_MODULE "Cordic_pipelined_top"
set PART       "xczu28dr-ffvg1517-2-e"
set STAGES     16
set CLK_PERIOD 4.0

# Risolve i percorsi rispetto alla cartella in cui si trova questo script
set SCRIPT_DIR [file dirname [file normalize [info script]]]
set SRC_DIR    "$SCRIPT_DIR/../RTL"
set OUT_DIR    "$SCRIPT_DIR/build"

file mkdir $OUT_DIR

# Lettura dei file sorgenti
set vhdl_files [glob -nocomplain "$SRC_DIR/*.vhd"]
if {[llength $vhdl_files] == 0} {
    puts "ERRORE: Nessun file .vhd trovato in $SRC_DIR"
    exit 1
}
read_vhdl -vhdl2008 $vhdl_files

# File vincolo
set xdc_file "$OUT_DIR/ooc_timing.xdc"
set fp [open $xdc_file w]
puts $fp "create_clock -name clk_i -period $CLK_PERIOD \[get_ports clk_i\]"
close $fp
read_xdc $xdc_file

# Sintesi OoC
synth_design -top $TOP_MODULE \
             -part $PART \
             -mode out_of_context \
             -generic STAGES=$STAGES

# Implementazione
opt_design
place_design
phys_opt_design
route_design

# Report e checkpoint
report_utilization    -file "$OUT_DIR/utilization_S${STAGES}.rpt"
report_timing_summary -file "$OUT_DIR/timing_S${STAGES}.rpt"
report_power          -file "$OUT_DIR/power_S${STAGES}.rpt"
write_checkpoint -force "$OUT_DIR/cordic_S${STAGES}_routed.dcp"

# Controllo timing e calcolo Fmax
set worst_path [get_timing_paths -max_paths 1 -setup]

puts "\n========================================================"
puts " RIEPILOGO BUILD: $TOP_MODULE (STAGES=$STAGES)"
puts "========================================================"
if {[llength $worst_path] > 0} {
    set wns  [get_property SLACK $worst_path]
    set fmax [expr {1000.0 / ($CLK_PERIOD - $wns)}]
    puts [format " Target Clock : %.2f ns (%.2f MHz)" $CLK_PERIOD [expr {1000.0 / $CLK_PERIOD}]]
    puts [format " Worst Slack  : %.3f ns" $wns]
    puts [format " Fmax Stimata : %.2f MHz" $fmax]
    puts " Report salvati in: $OUT_DIR/"
    puts "========================================================\n"

    if {$wns < 0.0} {
        puts "ATTENZIONE: Timing NON rispettato (WNS negativo)!"
        exit 1
    }
} else {
    puts "ATTENZIONE: Nessun percorso timing reg2reg trovato."
    puts "========================================================\n"
}
