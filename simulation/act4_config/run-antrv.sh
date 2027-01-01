#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "Usage: $0 <elf>" >&2
    exit 2
fi

elf=$(realpath -e -- "$1") || {
    echo "Cannot find ELF: $1" >&2
    exit 2
}
simulation_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
cd "$simulation_dir"

test_name=$(python3 - "$elf" <<'PY'
import sys
from pathlib import Path

from antrv_top_tests import act4_elfs_dir, tests

elf = Path(sys.argv[1])
cases = [
    (path, config["directory"])
    for config in tests["test_firmware"]
    for path in Path(config["directory"]).glob(config["pattern"])
]
matches = [(path, directory) for path, directory in cases if path.resolve() == elf]
if len(matches) != 1 or matches[0][1] != act4_elfs_dir:
    sys.exit(f"ELF must be a discovered ACT4 test: {elf}")
name = matches[0][0].stem
if sum(path.stem == name for path, _ in cases) != 1:
    sys.exit(f"Test name is not unique: {name}")
print(name)
PY
)

if [[ ! "$test_name" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
    echo "Unsupported test name: $test_name" >&2
    exit 2
fi

case_name="simulation.tests.test_firmware.test_firmware/case=$test_name"
case_dir=$(printf '%s' "$case_name" | sed 's/[^a-zA-Z0-9_.-]/_/g')
build_dir=${SIM_BUILD-build/waves-${WAVES:-0}}
if [[ -z "$build_dir" ]]; then
    echo "SIM_BUILD must not be empty" >&2
    exit 2
fi

mkdir -p build
exec 9>build/act4-adapter.lock
flock -x 9

if make sim TEST=test_firmware "$case_name"; then
    status_file="$build_dir/results/$case_dir/status.txt"
    if [[ -f "$status_file" ]] && [[ "$(<"$status_file")" == PASS ]]; then
        printf 'RVCP-SUMMARY: TEST PASSED - Test File "%s.S"\n' "$test_name"
        exit 0
    fi
    echo "Cocotb did not report PASS for $case_name (status: $status_file)" >&2
else
    echo "Simulation failed for $case_name" >&2
fi

printf 'RVCP-SUMMARY: TEST FAILED - Test File "%s.S"\n' "$test_name"
exit 1
