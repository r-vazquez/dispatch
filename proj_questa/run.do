# Build and run the dispatch unit simulation.
# Launch from this directory:   do run.do

if {[file exists work]} { vdel -all }
vlib work

vlog -sv -quiet \
    ../src/dispatch_unit.sv \
    ../src/tb/dispatch_tb.sv

vsim -voptargs=+acc work.dispatch_tb

do wave.do

run -all
