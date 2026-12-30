"""Run each selected cocotb test in its own simulator process."""

import argparse
import fcntl
import os
import re
import shlex
import subprocess
import sys
from importlib import import_module
from pathlib import Path
from xml.etree import ElementTree

from list_tests import get_test_result, list_tests, write_report


def run_case(make: str, build: Path, module: str, name: str, *, quiet: bool, prebuilt: bool = False) -> str:
    """Run one test case while recording its status and preventing duplicate runs."""
    directory = re.sub(r"[^A-Za-z0-9_.-]", "_", name)
    case_dir = (build / "results" / directory).resolve()
    case_dir.mkdir(parents=True, exist_ok=True)
    with (case_dir / "running.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print(f"FAIL {name} (case is already running)", flush=True)
            return "FAIL"
        os.utime(lock.fileno(), None)
        marker = case_dir / "status.txt"
        marker.write_text("RUNNING\n")
        status = execute_case(make, build, module, name, case_dir, quiet=quiet, prebuilt=prebuilt)
        marker.write_text(f"{status}\n")
        return status


def execute_case(
    make: str,
    build: Path,
    module: str,
    name: str,
    case_dir: Path,
    *,
    quiet: bool,
    prebuilt: bool,
) -> str:
    """Invoke Make for one filtered test case and report its result."""
    # Remove stale results before Make evaluates the regression target.
    (case_dir / "results.xml").unlink(missing_ok=True)
    exact_filter = shlex.quote(f"^{re.escape(name)}$").replace("$", "$$")
    command = [make, "--no-print-directory"]
    if prebuilt:
        command.append(f"--old-file={build / 'Vtop'}")
    command.extend(
        [
            "RUN_CASE=1",
            "regression",
            f"SIM_BUILD={build}",
            f"COCOTB_TEST_MODULES={module}",
            f"COCOTB_TEST_FILTER={exact_filter}",
            f"COCOTB_RESULTS_FILE={case_dir / 'results.xml'}",
            f"TRACE_FILE={case_dir / 'dump.fst'}",
        ]
    )
    print(f"RUN {name}", flush=True)
    with (case_dir / "simulation.log").open("wb") as log:
        if quiet:
            result = subprocess.run(command, stdout=log, stderr=subprocess.STDOUT, close_fds=False, check=False)
            returncode = result.returncode
        else:
            with subprocess.Popen(
                command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, close_fds=False
            ) as process:
                assert process.stdout is not None
                while chunk := process.stdout.read1(65536):
                    log.write(chunk)
                    log.flush()
                    sys.stdout.buffer.write(chunk)
                    sys.stdout.buffer.flush()
                returncode = process.wait()

    if returncode:
        detail = f" (exit code {returncode}"
        if quiet:
            detail += f"; log: {case_dir / 'simulation.log'}"
        print(f"FAIL {name}{detail})", flush=True)
        return "FAIL"

    try:
        status, _ = get_test_result(case_dir / "results.xml", name, check_running=False)
    except (OSError, ValueError, ElementTree.ParseError) as exc:
        print(f"FAIL {name} (invalid result: {exc})", flush=True)
        return "FAIL"
    if status not in ("PASS", "SKIP"):
        print(f"FAIL {name} (result: {status})", flush=True)
        return "FAIL"
    print(f"{status} {name}", flush=True)
    return status


def run_parallel(make: str, build: Path, cases: list[tuple[str, str]]) -> int:
    """Build the simulator once, then schedule test cases through Make's jobserver."""
    build.mkdir(parents=True, exist_ok=True)
    build_log = (build / "build.log").resolve()
    print("Building simulator...", flush=True)
    with build_log.open("w") as log:
        result = subprocess.run(
            [
                make,
                "--no-print-directory",
                "RUN_CASE=1",
                f"SIM_BUILD={build}",
                str(build / "Vtop"),
            ],
            stdout=log,
            stderr=subprocess.STDOUT,
            close_fds=False,
            check=False,
        )
    if result.returncode:
        print(f"Simulator build failed (exit code {result.returncode}; log: {build_log})", flush=True)
        return result.returncode

    targets = [f"case_{index}" for index in range(len(cases))]
    lines = [".PHONY: all " + " ".join(targets), "all: " + " ".join(targets)]
    for target, (module, name) in zip(targets, cases):
        command = shlex.join(
            [
                sys.executable,
                str(Path(__file__).resolve()),
                "--make",
                make,
                "--build",
                str(build),
                "--quiet",
                "--case",
                module,
                name,
            ]
        ).replace("$", "$$")
        lines.extend([f"{target}:", f"\t+@{command}"])

    # A recursive Make schedules cases using the parent Make's jobserver.
    result = subprocess.run(
        [make, "--no-print-directory", "-k", "-f", "-", "all"],
        input="\n".join(lines) + "\n",
        text=True,
        close_fds=False,
        check=False,
    )
    return result.returncode


def main() -> None:
    """Parse options, discover and select tests, then list, report, or run them."""
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--make", required=True)
    parser.add_argument("--build", type=Path, required=True)
    parser.add_argument("--list", action="store_true", help="List selected tests")
    parser.add_argument("--quiet", action="store_true", help="Save simulator output to per-test logs")
    parser.add_argument("--html", type=Path, help="Write an HTML status report")
    parser.add_argument("--case", nargs=2, metavar=("MODULE", "NAME"), help=argparse.SUPPRESS)
    args = parser.parse_args()

    if args.case:
        status = run_case(args.make, args.build, *args.case, quiet=args.quiet, prebuilt=True)
        if status == "FAIL":
            raise SystemExit(1)
        return

    modules = os.environ["COCOTB_TEST_MODULES"].split(",")
    # Example: `simulation.tests.test_hello_world.test_hello_world/elf=hello_world`.
    selected_case = os.environ.get("COCOTB_SELECTED_TEST_CASE", "")
    if selected_case:
        # Strip the test and parameter suffix; the example resolves to `simulation.tests.test_hello_world`.
        module = selected_case.split("/", 1)[0].rsplit(".", 1)[0]
        if module not in modules:
            raise SystemExit(f"Test case {selected_case} is not in the selected TEST module")
        modules = [module]
    cases = []
    warnings = []
    for module in modules:
        test_module = import_module(module)
        tests = list_tests(test_module)
        missing_inputs = getattr(test_module, "MISSING_TEST_INPUTS", [])
        for pattern in missing_inputs:
            warnings.append(f"No tests found for {pattern} in {module}; build the required inputs first.")
        if not tests and not missing_inputs:
            warnings.append(f"No tests found in {module}; build the required inputs first.")
        cases.extend((module, name) for name in tests)
    if warnings and not args.html and not selected_case:
        raise SystemExit("\n".join(warnings))
    if selected_case:
        cases = [(module, name) for module, name in cases if name == selected_case]
        if not cases:
            raise SystemExit(f"Test case not found: {selected_case}")
    if not cases and not args.html:
        raise SystemExit("No cocotb tests found in the selected modules")

    names = [re.sub(r"[^A-Za-z0-9_.-]", "_", name) for _, name in cases]
    if len(set(names)) != len(names):
        raise SystemExit("Test names collide after conversion to result directory names")

    if args.html:
        write_report(
            args.html,
            [[directory, name] for (_, name), directory in zip(cases, names)],
            args.build / "results",
            Path.cwd(),
            warnings=warnings,
        )
        return

    if args.list:
        for _, name in cases:
            print(name)
        return

    if args.quiet:
        raise SystemExit(run_parallel(args.make, args.build, cases))

    statuses = [run_case(args.make, args.build, module, name, quiet=False) for module, name in cases]
    failed = [name for (_, name), status in zip(cases, statuses) if status == "FAIL"]
    print(
        f"\nTests: {len(cases)}, passed: {statuses.count('PASS')}, "
        f"failed: {len(failed)}, skipped: {statuses.count('SKIP')}"
    )
    if failed:
        raise SystemExit("Failed tests: " + ", ".join(failed))


if __name__ == "__main__":
    main()
