"""Aggregate mirrored CPU fixtures from regulation_check.gd with SK_BATCH=1."""
import json
import re
from collections import defaultdict
from pathlib import Path
import sys


def read_batch(path):
    data = Path(path).read_text(encoding="utf-8-sig").splitlines()
    if any(s.startswith(("SCRIPT ERROR", "FAIL ")) for s in data):
        raise ValueError(f"Failed run {path}")
    rows = []
    for line in data:
        if line.startswith("Half seconds "):
            duration = int(line.split()[-1])
        elif line.startswith("Seed "):
            seed = int(line.split()[-1])
            zones = metrics = result = None
        elif line.startswith("ZONES "):
            zones = list(map(int, re.findall(r"\d+", line)))
        elif line.startswith("METRICS "):
            metrics = json.loads(line[8:])
        elif line.startswith("MATCH "):
            result = list(map(int, re.findall(r"\d+", line)))
        elif line.startswith("FINAL "):
            if not line.endswith("ended true") or not zones or not metrics or not result:
                raise ValueError(f"Incomplete match {path}")
            size, side, *stats = result
            if sum(stats[2:4]) != len(metrics["shots"]) or any(s[1] > 2 for s in metrics["shots"]):
                raise ValueError(f"Check shot counts and overtime in {path}")
            rows.append(((size, duration, seed, side), zones + stats + metrics["xg"]))
    if len(rows) != 2 or rows[0][0][:-1] != rows[1][0][:-1] or {key[-1] for key, _ in rows} != {0, 1}:
        raise ValueError(f"Expected one mirrored pair per log {path}")
    return rows


if __name__ == "__main__":
    totals = defaultdict(list)
    seen = set()
    for path in sys.argv[1:]:
        for key, row in read_batch(path):
            if key in seen:
                raise ValueError(f"Duplicate fixture {key}")
            seen.add(key)
            totals[key[:2]].append(row)
    print("Size, half seconds, matches | entries danger goals shots passes control ticks xG (blue/red)")
    for key, rows in sorted(totals.items()):
        sums = list(map(sum, zip(*rows, strict=True)))
        print(*key, len(rows), "|", *(f"{a:g}/{b:g}" for a,b in zip(sums[::2], sums[1::2])))
