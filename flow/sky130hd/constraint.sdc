# The SKY130 HD typical library uses ns and pF. Start at 20 MHz.
current_design Matrix
create_clock -name core_clk -period 50 [get_ports clk]
set_clock_uncertainty -setup 0.5 [get_clocks core_clk]
set_clock_uncertainty -hold 0.05 [get_clocks core_clk]

# Model a synchronous neighbor with 10% of the period on each interface.
set data_inputs [all_inputs -no_clocks]
set_input_delay -clock core_clk -max 5 $data_inputs
set_input_delay -clock core_clk -min 0.5 $data_inputs
set_output_delay -clock core_clk -max 5 [all_outputs]
set_output_delay -clock core_clk -min -0.1 [all_outputs]

# Assume 250 ps input transitions and a 5 fF load per output.
set_input_transition 0.25 $data_inputs
set_load 0.005 [all_outputs]
