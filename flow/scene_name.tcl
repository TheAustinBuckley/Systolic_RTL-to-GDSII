# OpenROAD 26Q2 returns the default scene as a string. ORFS 6101364b2
# calls get_name on it when drawing the clock tree after timing analysis.
# Handle only that literal in this final-report process. Forward real objects.
if {[get_scenes] eq "default"} {
    rename get_name matrix_original_get_name
    proc get_name {object args} {
        if {$object eq "default"} { return $object }
        return [matrix_original_get_name $object {*}$args]
    }
}
