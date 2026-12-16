# Reuse the final design and extracted RC. Select the ORFS RVT libraries.
set prefix build/results/asap7/Matrix/base/6_final
foreach {group suffix} {AO 211120.lib.gz INVBUF 220122.lib.gz OA 211120.lib.gz SIMPLE 211120.lib.gz SEQ 220123.lib} {
    read_liberty $::env(ORFS)/platforms/asap7/lib/NLDM/asap7sc7p5t_${group}_RVT_$::env(PVT)_nldm_$suffix
}
read_db $prefix.odb
read_sdc $prefix.sdc
read_spef $prefix.spef
# Check both extrema with the routed clock tree.
report_checks -path_delay min_max -digits 2
report_worst_slack -min -digits 2
report_worst_slack -max -digits 2
report_tns -min
report_tns -max
