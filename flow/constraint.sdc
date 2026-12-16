# ASAP7 time units are ps. Start at 100 MHz with margin for clock variation.
current_design Matrix
create_clock -name core_clk -period 10000 [get_ports clk]
set_clock_uncertainty -setup 100 [get_clocks core_clk]
set_clock_uncertainty -hold 10 [get_clocks core_clk]

# Assume a synchronous neighbor. Include reset and start in the input budget.
set data_inputs [all_inputs -no_clocks]
set_input_delay -clock core_clk -max 1000 $data_inputs
set_input_delay -clock core_clk -min 100 $data_inputs
# Reserve 1 ns for downstream setup and 20 ps for downstream hold.
set_output_delay -clock core_clk -max 1000 [all_outputs]
set_output_delay -clock core_clk -min -20 [all_outputs]
# Assume 50 ps input edges and a 5 fF load per output.
set_input_transition 50 $data_inputs
set_load 5 [all_outputs]
