"""Copy Matrix and every reachable CDL subcircuit for KLayout LVS."""
import re
import sys
from pathlib import Path

# Keep the generated top and all referenced library definitions verbatim.
top, library, output = map(Path, sys.argv[1:])
cells = {}
for path in (top, library):
    for match in re.finditer(r"^\.SUBCKT\s+(\S+).*?^\.ENDS[^\n]*", path.read_text(), re.M | re.S | re.I):
        name = match[1].lower()
        if name in cells:
            raise ValueError(f"Duplicate subcircuit {name}")
        cells[name] = match[0]

# These ORFS CDL files put the master last on each X instance. Fail if missing.
used = {}
pending = ["matrix"]
while pending:
    name = pending.pop()
    if name in used:
        continue
    used[name] = cells[name]
    for line in re.sub(r"\n\s*\+", " ", cells[name]).splitlines():
        if line.strip().lower().startswith("x"):
            pending.append(line.split()[-1].lower())

output.write_text("\n\n".join(used.values()) + "\n")
print(f"Included Matrix and {len(used)-1} referenced masters.")
