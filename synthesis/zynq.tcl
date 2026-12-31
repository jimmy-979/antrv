set top [lindex $argv 0]
set part [lindex $argv 1]
set netlist [lindex $argv 2]
set dcp [lindex $argv 3]
set bit [lindex $argv 4]
set xdc [lindex $argv 5]
set utilization [lindex $argv 6]
set mode [lindex $argv 7]

if {$mode eq "impl"} {
  read_verilog $netlist
  link_design -part $part -top $top
  if {[string length $xdc] > 0} {
    read_xdc $xdc
  }
  opt_design
  place_design
  phys_opt_design
  route_design
  report_utilization -hierarchical -file $utilization
  write_checkpoint -force $dcp
} elseif {$mode eq "bit"} {
  open_checkpoint $dcp
  write_bitstream -force $bit
}
