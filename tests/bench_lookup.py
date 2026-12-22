"""Compare end-to-end sequential and sorted lookup latency on the same index."""

import argparse
import json
import subprocess
import tempfile
import time
from pathlib import Path
from statistics import median

from verify_session import Session

ROOT = Path(__file__).resolve().parents[1]
NATIVE = ROOT / "_build/native/release/build/cmd/main/main.exe"


def measure(binary, path, args, addresses, repeat):
    command = [binary, "find", path, *args]
    commands = {"scan": command, "sorted": [*command, "--sorted"]}
    samples = {key: [] for key in commands}
    reference = None
    for i in range(repeat + 1):
        # Warm up both paths once, then alternate which one goes first.
        for key in ("scan", "sorted") if i % 2 == 0 else ("sorted", "scan"):
            start = time.perf_counter_ns()
            output = subprocess.check_output(commands[key], timeout=60)
            elapsed = (time.perf_counter_ns() - start) / 1_000_000
            if reference is None:
                actual = [int(row["address"]) for row in json.loads(output)]
                if actual != list(addresses):
                    raise AssertionError((args, actual, addresses))
                reference = output
            elif output != reference:
                raise AssertionError(f"Different output for {commands[key]}")
            if i:
                samples[key].append(elapsed)
    return median(samples["scan"]), median(samples["sorted"])


def measure_session(binary, path, cases, repeat):
    start = time.perf_counter_ns()
    with Session([binary], path) as service:
        # Full records let us check the same source addresses as the one-shot CLI.
        for label, args, addresses in cases:
            request = {"name": args[0], "full": True}
            if "--prefix" in args:
                request.update(prefix=True, offset=int(args[args.index("--offset") + 1]),
                               limit=int(args[args.index("--limit") + 1]))
            samples = []
            for i in range(repeat + 1):
                before = time.perf_counter_ns()
                reply = service.request(request)
                end = time.perf_counter_ns()
                if "error" in reply or [
                    int(row["address"]) for row in reply["items"]
                ] != list(addresses):
                    raise AssertionError((request, reply))
                if i:
                    samples.append((end - before) / 1_000_000)
                elif label == "exact":
                    print(f"serve startup through first result: {(end - start) / 1_000_000:.2f} ms")
            print(f"serve {label:<16} warm median {median(samples):.3f} ms")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--binary", type=Path, default=NATIVE, help="native CLI path")
    parser.add_argument("--repeat", type=int, default=5, help="timed runs per case and mode")
    parser.add_argument("--session", action="store_true", help="also time a persistent editor process")
    options = parser.parse_args()
    binary = options.binary.resolve()
    if not binary.is_file():
        parser.error(f"Build the native release first. Missing file {binary}")
    if options.repeat < 1:
        parser.error("--repeat must be positive")

    with tempfile.TemporaryDirectory(prefix="readtags-bench-") as folder:
        path = Path(folder) / "sorted.tags"
        with path.open("w", encoding="utf-8", newline="\n") as out:
            out.write("!_TAG_FILE_SORTED\t1\t/sorted/\n")
            for i in range(250_000):
                out.write(f'fn{i // 4:06d}\tsrc/{i:06d}.c\t{i + 1};"\tf\tline:{i + 1}\n')
        print(f"250000 rows, {path.stat().st_size} bytes, median of {options.repeat} runs (ms)")
        print(f"{'query':<16}{'hits':>6}{'scan':>12}{'sorted':>12}")
        cases = [
            ("exact", ["fn046875"], range(187501, 187505)),
            (
                "prefix page",
                ["fn0468", "--prefix", "--offset", "4", "--limit", "20"],
                range(187205, 187225),
            ),
            ("miss", ["fn062500"], range(0)),
        ]
        for label, args, addresses in cases:
            scan, fast = measure(binary, path, args, addresses, options.repeat)
            print(f"{label:<16}{len(addresses):>6}{scan:>12.2f}{fast:>12.2f}")
        if options.session:
            measure_session(binary, path, cases, options.repeat)


if __name__ == "__main__":
    main()
