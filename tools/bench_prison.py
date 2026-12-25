"""Repeatable two-player room benchmark. Run with python -m tools.bench_prison."""

import argparse
import json
import random
import time
import tracemalloc
from pathlib import Path

from server.cell_block import CellBlockSession
from server.session import HZ, ROLES


def simulate(seconds, record=False):
    random.seed(47)
    game = CellBlockSession()
    game.reunited = True
    game.open_doors.update("nsABY")
    size = 0
    samples = []
    for tick in range(seconds * HZ):
        game.tick({})
        if tick % 2:
            for role in ROLES:
                frame = json.dumps(game.view(role), separators=(",", ":"), sort_keys=True)
                size += len(frame.encode())
                if record and tick % HZ == 1:
                    samples.append(frame)
    return size, samples


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seconds", type=int, default=30)
    parser.add_argument(
        "--dump", type=Path, help="Write recorded frames JSON for render_profile.gd"
    )
    args = parser.parse_args()
    simulate(1)
    start = time.perf_counter()
    size, samples = simulate(args.seconds, record=bool(args.dump))
    elapsed = time.perf_counter() - start
    tracemalloc.start()
    simulate(5)
    peak_kib = tracemalloc.get_traced_memory()[1] / 1024
    tracemalloc.stop()
    if args.dump:
        args.dump.write_text(json.dumps(samples), encoding="utf-8")
    print(
        f"{elapsed * 1000 / (args.seconds * HZ):.3f} ms/tick, "
        f"{size / args.seconds / 1024:.1f} KiB/s before compression, "
        f"{peak_kib:.0f} KiB Python peak"
    )


if __name__ == "__main__":
    main()
