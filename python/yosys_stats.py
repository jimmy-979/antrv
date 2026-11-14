import argparse
import re
import sys
from collections import Counter
from pathlib import Path

# ANSI colors
RESET = "\033[0m"
BOLD = "\033[1m"

CYAN = "\033[36m"
GREEN = "\033[32m"
MAGENTA = "\033[35m"


def parse_module_statistics(section):
    """Parse local cell and submodule statistics."""

    resources = Counter()
    submodules = Counter()

    context = None

    for line in section.splitlines():
        stripped = line.strip()

        if not stripped:
            continue

        # Identify statistics section.
        match = re.match(
            r"^\s*\d+\s+(cells|submodules)\s*$",
            line,
        )

        if match:
            context = match.group(1)
            continue

        # Parse entries.
        match = re.match(
            r"^\s*(?P<count>\d+)(?P<separator>\s+)(?P<name>\S.*)$",
            line,
        )

        if not match:
            continue

        # Child entries have additional spacing.
        if len(match.group("separator")) <= 1:
            continue

        count = int(match.group("count"))
        name = match.group("name").strip()

        if context == "cells":
            resources[name] += count

        elif context == "submodules":
            submodules[name] += count

    return resources, submodules


def parse_statistics(log):
    """Parse all module statistics from the final Yosys statistics section."""

    marker_pos = log.rfind("Printing statistics.")

    if marker_pos == -1:
        raise ValueError("Could not find Yosys 'Printing statistics.' section")

    stats_log = log[marker_pos:]

    # Find all module sections.
    sections = list(
        re.finditer(
            r"^===\s+(?P<module>.+?)\s+===\s*$",
            stats_log,
            re.MULTILINE,
        )
    )

    if not sections:
        raise ValueError("Could not find module statistics")

    modules = {}

    for index, match in enumerate(sections):
        module = match.group("module").strip()

        # Ignore design hierarchy section.
        if module == "design hierarchy":
            continue

        end = (
            sections[index + 1].start() if index + 1 < len(sections) else len(stats_log)
        )

        section = stats_log[match.end() : end]

        resources, submodules = parse_module_statistics(section)

        modules[module] = {
            "resources": resources,
            "submodules": submodules,
            "children": {},
        }

    if not modules:
        raise ValueError("No module statistics found")

    # First module is the top module.
    top = next(iter(modules))

    return {
        "top": top,
        "modules": modules,
    }


def build_hierarchy(stats):
    """Resolve child modules and identify primitive resources."""

    modules = stats["modules"]
    known_modules = set(modules)

    for module, data in modules.items():
        for name, count in data["submodules"].items():
            if name in known_modules:
                data["children"][name] = count
            else:
                # Primitive cells are reported as submodules
                # when hierarchy is preserved.
                data["resources"][name] += count

    return stats


def get_module_label(module):
    """Return a readable module/instance label."""

    if "$" not in module:
        return module

    module_type, instance_path = module.split("$", 1)

    instance = instance_path.split(".")[-1]

    return f"{module_type} [{instance}]"


def get_resource_types(stats):
    """Return all primitive resource types."""

    resources = set()

    for data in stats["modules"].values():
        resources.update(data["resources"])

    return sorted(resources)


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

    # Rows
    for row in rows:
        cells = []

        is_total = row[1] == "TOTAL"

        for index, (value, width) in enumerate(zip(row, widths)):
            value = str(value)

            if index == 0 or index >= 2:
                value = f"{value:>{width}}"
            else:
                value = f"{value:<{width}}"

            if color:
                if is_total:
                    value = f"{BOLD}{GREEN}{value}{RESET}"

            cells.append(value)

        lines.append("| " + " | ".join(cells) + " |")

        if is_total:
            lines.append(border)

    return "\n".join(lines)


def format_hierarchy(stats, color=True):
    """Format local resource usage as a hierarchy table with totals."""

    modules = stats["modules"]
    resource_types = get_resource_types(stats)

    headers = [
        "Level",
        "Module",
        *resource_types,
    ]

    rows = []
    totals = Counter()

    def add_module(module, level=0, path=None):

        if path is None:
            path = set()

        if module in path:
            raise ValueError(f"Circular hierarchy detected at '{module}'")

        path = path | {module}

        data = modules[module]
        label = get_module_label(module)

        local_resources = data["resources"]

        rows.append(
            [
                level,
                label,
                *[local_resources.get(resource, 0) for resource in resource_types],
            ]
        )

        # Accumulate local resources for each instance.
        for resource, count in local_resources.items():
            totals[resource] += count

        # Visit child modules.
        for child, count in data["children"].items():
            for _ in range(count):
                add_module(child, level + 1, path)

    add_module(stats["top"])

    # Final totals row.
    rows.append(
        [
            "",
            "TOTAL",
            *[totals.get(resource, 0) for resource in resource_types],
        ]
    )

    return format_table(headers, rows, color=color)


def format_summary(stats, color=True):
    """Return the complete synthesis report."""

    title = "Hierarchical Local Resource Usage"

    if color:
        title = f"{BOLD}{MAGENTA}{title}{RESET}"

    return title + "\n" + format_hierarchy(stats, color=color)


def main():

    parser = argparse.ArgumentParser(
        description=(
            "Parse Yosys synthesis logs and generate "
            "hierarchical local resource statistics."
        )
    )

    parser.add_argument(
        "input_log",
        type=Path,
        help="Yosys synthesis log to parse",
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

    except OSError as exc:
        print(
            f"error: could not read '{args.input_log}': {exc}",
            file=sys.stderr,
        )
        return 1

    # --------------------------------------------------------------
    # Parse statistics
    # --------------------------------------------------------------

    try:
        stats = parse_statistics(log)
        stats = build_hierarchy(stats)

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
        args.output_log.write_text(format_summary(stats, color=False) + "\n")

    except OSError as exc:
        print(
            f"error: could not write '{args.output_log}': {exc}",
            file=sys.stderr,
        )
        return 1

    # --------------------------------------------------------------
    # Print colored report
    # --------------------------------------------------------------

    print(format_summary(stats, color=True))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
