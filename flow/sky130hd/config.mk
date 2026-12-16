# Keep the same Matrix RTL and let ORFS separate results by platform.
PROJECT_ROOT := $(abspath $(dir $(DESIGN_CONFIG))/../..)
export DESIGN_NAME = Matrix
export PLATFORM = sky130hd
export VERILOG_FILES = $(sort $(wildcard $(PROJECT_ROOT)/design/*.v))
export SDC_FILE = $(PROJECT_ROOT)/flow/sky130hd/constraint.sdc

# Match the ASAP7 utilization and density, with a 10 um core margin.
export CORE_UTILIZATION = 35
export CORE_ASPECT_RATIO = 1
export CORE_MARGIN = 10
export PLACE_DENSITY = 0.50

# Share the compatibility hook for the ORFS clock tree screenshot.
export POST_FINAL_REPORT_TCL = $(PROJECT_ROOT)/flow/scene_name.tcl
