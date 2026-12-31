import argparse
import re
import sys
from pathlib import Path

RESET = "\033[0m"
BOLD = "\033[1m"
CYAN = "\033[36m"
GREEN = "\033[32m"
MAGENTA = "\033[35m"


def parse_report_device(report: str) -> str:
    match = re.search(r"^\|\s*Device\s*:\s*(\S+)\s*$", report, re.MULTILINE)
    if not match:
        raise ValueError("Could not find Vivado report 'Device' field")
    return match.group(1)


def parse_utilization(report: str) -> dict[str, int]:
    marker = re.search(
        r"^1\. Utilization by Hierarchy\s*$",
        report,
        re.MULTILINE,
    )
    if not marker:
        raise ValueError("Could not find Vivado 'Utilization by Hierarchy' section")

    section = report[marker.end() :]
    data_rows = re.findall(
        r"^\|\s*([^|]+?)\s*\|\s*\([^|]*?\)\s*\|"
        r"\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|"
        r"\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*$",
        section,
        re.MULTILINE,
    )
    if not data_rows:
        raise ValueError("Could not find Vivado hierarchy utilization data")

    instance, *values = data_rows[0]
    instance = instance.strip()
    names = ["Total LUTs", "Logic LUTs", "LUTRAMs", "SRLs", "FFs", "RAMB36", "RAMB18", "DSP Blocks"]
    resources = dict(zip(names, map(int, values)))
    resources["Instance"] = instance
    return resources


DEVICE_TOTALS = {
    "xc7z010clg400-1": {
        "Total LUTs": 17600,
        "Logic LUTs": 17600,
        "LUTRAMs": 17600,
        "SRLs": 17600,
        "FFs": 35200,
        "RAMB36": 30,
        "RAMB18": 60,
        "DSP Blocks": 80,
    },
    "xc7z020clg400-1": {
        "Total LUTs": 53200,
        "Logic LUTs": 53200,
        "LUTRAMs": 53200,
        "SRLs": 53200,
        "FFs": 106400,
        "RAMB36": 70,
        "RAMB18": 140,
        "DSP Blocks": 220,
    },
}


def format_table(resources: dict[str, int], part: str, color: bool = True) -> str:
    totals = DEVICE_TOTALS.get(part)
    if totals is None:
        raise ValueError(f"No utilization totals configured for Vivado part '{part}'")

    rows = []
    for name in ["Total LUTs", "Logic LUTs", "LUTRAMs", "SRLs", "FFs", "RAMB36", "RAMB18", "DSP Blocks"]:
        used = resources[name]
        available = totals[name]
        percent = round(used * 100 / available) if available else 0
        rows.append((name, used, available, f"{percent}%"))

    widths = [
        max(len("Resource"), *(len(row[0]) for row in rows)),
        max(len("Used"), *(len(str(row[1])) for row in rows)),
        max(len("Available"), *(len(str(row[2])) for row in rows)),
        max(len("Utilization"), *(len(row[3]) for row in rows)),
    ]
    border = "+" + "+".join("-" * (width + 2) for width in widths) + "+"

    def style(value: str, width: int, color_code: str) -> str:
        formatted = f"{value:<{width}}"
        return f"{color_code}{formatted}{RESET}" if color else formatted

    lines = [border]
    lines.append(
        "| "
        + style("Resource", widths[0], BOLD + CYAN)
        + " | "
        + style("Used", widths[1], BOLD + CYAN)
        + " | "
        + style("Available", widths[2], BOLD + CYAN)
        + " | "
        + style("Utilization", widths[3], BOLD + CYAN)
        + " |"
    )
    lines.append(border)

    for name, used, available, percent in rows:
        lines.append(
            "| "
            + style(name, widths[0], GREEN)
            + " | "
            + style(str(used), widths[1], GREEN)
            + " | "
            + style(str(available), widths[2], GREEN)
            + " | "
            + style(percent, widths[3], GREEN)
            + " |"
        )

    lines.append(border)
    title = "Device Utilization"
    if color:
        title = f"{BOLD}{MAGENTA}{title}{RESET}"
    return title + "\n" + "\n".join(lines)


def main() -> int:
    parser = argparse.ArgumentParser(description="Parse a Vivado utilization report and print a formatted summary.")
    parser.add_argument("input_report", type=Path)
    parser.add_argument("output_report", type=Path)
    parser.add_argument("--part", required=True)
    args = parser.parse_args()

    try:
        report = args.input_report.read_text()
        report_part = parse_report_device(report)
        resources = parse_utilization(report)
    except (OSError, UnicodeError, ValueError) as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    if report_part != args.part:
        print(
            f"error: report device '{report_part}' does not match requested device '{args.part}'",
            file=sys.stderr,
        )
        return 1

    if args.part not in DEVICE_TOTALS:
        print(f"error: unsupported Vivado device '{args.part}'", file=sys.stderr)
        return 1

    try:
        summary = format_table(resources, args.part)
    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    try:
        args.output_report.parent.mkdir(parents=True, exist_ok=True)
        args.output_report.write_text(summary + "\n")
    except OSError as exc:
        print(f"error: could not write '{args.output_report}': {exc}", file=sys.stderr)
        return 1

    print(summary)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
