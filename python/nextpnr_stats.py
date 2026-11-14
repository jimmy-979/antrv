import argparse
import re
import sys
from pathlib import Path

# ANSI colors
RESET = "\033[0m"
BOLD = "\033[1m"

CYAN = "\033[36m"
GREEN = "\033[32m"
BLUE = "\033[34m"
MAGENTA = "\033[35m"


def parse_statistics(log: str) -> list[tuple[str, int, int, str]]:
    """Extract all resources from the final device utilization section."""

    markers = list(
        re.finditer(
            r"^Info:\s*\*?Device utili[sz]ation:\s*\*?\s*$",
            log,
            re.MULTILINE | re.IGNORECASE,
        )
    )

    if not markers:
        raise ValueError("Could not find nextpnr 'Device utilization' section")

    statistics = []

    pattern = re.compile(
        r"^\s*Info:\s*\*?"
        r"(?P<name>\S+):\s*"
        r"(?P<used>\d+)\s*/\s*"
        r"(?P<total>\d+)\s+"
        r"\(?\s*(?P<percent>\d+(?:\.\d+)?)%\s*\)?"
        r"\s*\*?\s*$"
    )

    for line in log[markers[-1].end() :].splitlines():
        if not line.strip() and not statistics:
            continue

        match = pattern.fullmatch(line)

        if not match:
            if re.match(r"^\s*Info:\s*\S+:", line):
                raise ValueError(
                    f"Malformed resource utilization entry: {line.strip()}"
                )

            break

        statistics.append(
            (
                match.group("name"),
                int(match.group("used")),
                int(match.group("total")),
                match.group("percent"),
            )
        )

    if not statistics:
        raise ValueError("No resource utilization entries found in nextpnr section")

    return statistics


def format_table(headers, rows, color=True):
    """Format a generic ASCII table."""

    widths = [
        max(
            len(str(header)),
            *(len(str(row[i])) for row in rows),
        )
        for i, header in enumerate(headers)
    ]

    border = "+" + "+".join("-" * (width + 2) for width in widths) + "+"

    lines = [border]

    # Header
    header_cells = []

    for header, width in zip(headers, widths):
        value = f"{header:<{width}}"

        if color:
            value = f"{BOLD}{CYAN}{value}{RESET}"

        header_cells.append(value)

    lines.append("| " + " | ".join(header_cells) + " |")
    lines.append(border)

    # Data
    for row in rows:
        cells = []

        for index, (value, width) in enumerate(zip(row, widths)):
            value = str(value)

            # Resource name
            if index == 0:
                value = f"{value:<{width}}"

                if color:
                    value = f"{BLUE}{value}{RESET}"

            # Numeric columns
            else:
                value = f"{value:>{width}}"

                if color:
                    value = f"{GREEN}{value}{RESET}"

            cells.append(value)

        lines.append("| " + " | ".join(cells) + " |")

    lines.append(border)

    return "\n".join(lines)


def format_summary(
    statistics: list[tuple[str, int, int, str]],
    color: bool = True,
) -> str:
    """Return the device utilization summary as a formatted table."""

    headers = [
        "Resource",
        "Used",
        "Available",
        "Utilization",
    ]

    rows = [
        [
            name,
            used,
            total,
            f"{percent}%",
        ]
        for name, used, total, percent in statistics
    ]

    title = "Device Utilization"

    if color:
        title = f"{BOLD}{MAGENTA}{title}{RESET}"

    return title + "\n" + format_table(headers, rows, color=color)


def main() -> int:

    parser = argparse.ArgumentParser(
        description=(
            "Parse a nextpnr log and generate a formatted device utilization report."
        )
    )

    parser.add_argument(
        "input_log",
        type=Path,
        help="nextpnr log to parse",
    )

    parser.add_argument(
        "output_log",
        type=Path,
        help="File where the formatted statistics will be written",
    )

    args = parser.parse_args()

    # --------------------------------------------------------------
    # Read input log
    # --------------------------------------------------------------

    try:
        log = args.input_log.read_text()

    except (OSError, UnicodeError) as exc:
        print(
            f"error: could not read '{args.input_log}': {exc}",
            file=sys.stderr,
        )
        return 1

    # --------------------------------------------------------------
    # Parse statistics
    # --------------------------------------------------------------

    try:
        statistics = parse_statistics(log)

    except ValueError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    # --------------------------------------------------------------
    # Create output directory
    # --------------------------------------------------------------

    try:
        args.output_log.parent.mkdir(
            parents=True,
            exist_ok=True,
        )

    except OSError as exc:
        print(
            f"error: could not create output directory "
            f"'{args.output_log.parent}': {exc}",
            file=sys.stderr,
        )
        return 1

    # --------------------------------------------------------------
    # Write plain-text report
    # --------------------------------------------------------------

    try:
        args.output_log.write_text(format_summary(statistics, color=False) + "\n")

    except OSError as exc:
        print(
            f"error: could not write '{args.output_log}': {exc}",
            file=sys.stderr,
        )
        return 1

    # --------------------------------------------------------------
    # Print colored report
    # --------------------------------------------------------------

    print(format_summary(statistics, color=True))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
