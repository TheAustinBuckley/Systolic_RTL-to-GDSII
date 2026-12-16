# Resolve inputs relative to this repository even when make runs in ORFS.
PROJECT_ROOT := $(abspath $(dir $(DESIGN_CONFIG))/..)
export DESIGN_NAME = Matrix
export PLATFORM = asap7
export VERILOG_FILES = $(sort $(wildcard $(PROJECT_ROOT)/design/*.v))
export SDC_FILE = $(PROJECT_ROOT)/flow/constraint.sdc

# Use the slow corner and leave routing space around the nine PEs.
export CORNER = WC
export CORE_UTILIZATION = 35
export CORE_ASPECT_RATIO = 1
export CORE_MARGIN = 1
export PLACE_DENSITY = 0.50

# Bridge the scene-name API used by the ORFS clock tree screenshot.
export POST_FINAL_REPORT_TCL = $(PROJECT_ROOT)/flow/scene_name.tcl
