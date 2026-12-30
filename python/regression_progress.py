"""Display progress for the isolated cocotb regression."""

import argparse
import os
import re
import selectors
import shutil
import signal
import subprocess
import sys
import time

ANSI = re.compile(r"\x1b\[[0-9;]*m")
SPINNER = ("⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏")


def run(command: list[str], total: int) -> int:
    started = time.monotonic()
    running: set[str] = set()
    finished: dict[str, str] = {}
    interactive = sys.stdout.isatty()

    def summary(compact: bool = False) -> str:
        seconds = int(time.monotonic() - started)
        hours, remainder = divmod(seconds, 3600)
        minutes, seconds = divmod(remainder, 60)
        completed = len(finished)
        filled = min(10, completed * 10 // total) if total else 10
        bar = "#" * filled + "-" * (10 - filled)
        if compact:
            return (
                f"[{bar}] {completed}/{total} | "
                f"{hours:02}:{minutes:02}:{seconds:02} | "
                f"Passed: {list(finished.values()).count('PASS')} | "
                f"Failed: {list(finished.values()).count('FAIL')} | "
                f"Running: {len(running)}"
            )
        return (
            f"[{bar}] Tests: {completed}/{total} completed | Running: {len(running)} | "
            f"Passed: {list(finished.values()).count('PASS')} | "
            f"Failed: {list(finished.values()).count('FAIL')} | "
            f"Skipped: {list(finished.values()).count('SKIP')} | "
            f"Elapsed: {hours:02}:{minutes:02}:{seconds:02}"
        )

    def styled(text: str) -> str:
        if not interactive:
            return text
        text = re.sub(r"\[[#-]+\]", lambda match: f"\033[36m{match[0]}\033[0m", text)
        for label, color in (
            ("Passed", 32),
            ("Failed", 31),
            ("Running", 36),
            ("Skipped", 33),
        ):
            text = re.sub(
                rf"{label}: \d+",
                lambda match, color=color: f"\033[{color}m{match[0]}\033[0m",
                text,
            )
        return text

    def draw() -> None:
        if not interactive:
            return

        width = shutil.get_terminal_size().columns
        elapsed = int(time.monotonic() - started)

        completed = len(finished)
        percent = completed * 100 // total if total else 100

        hours, remainder = divmod(elapsed, 3600)
        minutes, seconds = divmod(remainder, 60)
        elapsed_str = f"{hours}:{minutes:02}:{seconds:02}"

        spinner = SPINNER[int(time.monotonic() * 10) % len(SPINNER)]

        cyan = "\033[36m"
        magenta = "\033[35m"
        green = "\033[32m"
        orange = "\033[38;5;208m"
        gray = "\033[90m"
        reset = "\033[0m"

        prefix = f"{cyan}{spinner} Running regression...{reset} "
        suffix = (
            f"  {green}{completed}/{total}{reset}"
            f"  {magenta}{percent}%{reset}"
            f" {cyan}running:{reset} {len(running)}"
            f" {gray}elapsed:{reset} {orange}{elapsed_str}{reset}"
        )

        # Keep the progress bar within the terminal width.
        bar_width = max(5, min(48, width - 66))

        filled = min(bar_width, completed * bar_width // total) if total else bar_width

        bar = f"{magenta}{'━' * filled}{reset}{gray}{'━' * (bar_width - filled)}{reset}"

        line = prefix + bar + suffix

        print(f"\r\033[2K{line}", end="", flush=True)

    def output(line: str) -> None:
        plain = ANSI.sub("", line)
        match = re.match(r"^(RUN|PASS|FAIL|SKIP) (\S+)(.*)$", plain)
        if match:
            status, name, _ = match.groups()
            if status == "RUN":
                running.add(name)
            else:
                running.discard(name)
                finished[name] = status
            if interactive:
                color = {"RUN": 36, "PASS": 32, "FAIL": 31, "SKIP": 33}[status]
                line = f"\033[{color}m{status}\033[0m{plain[len(status) :]}"
        if interactive:
            print("\r\033[2K", end="")
        print(line, flush=True)
        draw()

    # Recursive Make's jobserver descriptors must reach the child Make process.
    process = subprocess.Popen(
        command,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        close_fds=False,
        start_new_session=True,
    )
    assert process.stdout is not None
    pending = b""
    interrupted = False
    with selectors.DefaultSelector() as selector:
        selector.register(process.stdout, selectors.EVENT_READ)
        draw()
        try:
            while selector.get_map():
                for key, _ in selector.select(timeout=0.08):
                    chunk = os.read(key.fd, 65536)
                    if not chunk:
                        selector.unregister(key.fileobj)
                        break
                    pending += chunk
                    while b"\n" in pending:
                        line, pending = pending.split(b"\n", 1)
                        output(line.decode(errors="replace"))
                draw()
            if pending:
                output(pending.decode(errors="replace"))
            result = process.wait()
        except KeyboardInterrupt:
            interrupted = True
            os.killpg(process.pid, signal.SIGINT)
            try:
                process.wait(timeout=5)
            except subprocess.TimeoutExpired:
                os.killpg(process.pid, signal.SIGKILL)
                process.wait()
            result = 130
        finally:
            process.stdout.close()
            if interactive:
                print("\r\033[2K", end="")
            print(
                styled(summary()) + (" | Interrupted" if interrupted else ""),
                flush=True,
            )
    return result if result >= 0 else 128 - result


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--make", default="make")
    parser.add_argument("--build", required=True)
    args = parser.parse_args()
    command = [
        sys.executable,
        os.path.join(os.path.dirname(__file__), "run_cocotb_tests.py"),
        "--make",
        args.make,
        "--build",
        args.build,
    ]
    discovery = subprocess.run(
        command + ["--list"],
        capture_output=True,
        text=True,
        close_fds=False,
        check=False,
    )
    if discovery.returncode:
        sys.stderr.write(discovery.stdout + discovery.stderr)
        raise SystemExit(discovery.returncode)
    names = discovery.stdout.splitlines()
    raise SystemExit(run(command + ["--quiet"], len(names)))


if __name__ == "__main__":
    main()
