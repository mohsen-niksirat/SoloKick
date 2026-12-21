"""Compare paired Godot regulation_check logs from two offline builds."""
import argparse
import json
import re
from pathlib import Path


def read(paths):
    games = {}
    for path in paths:
        active = False
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            if line.startswith(("FAIL ", "SCRIPT ERROR:")):
                raise ValueError(f"{path}: {line}")
            if line.startswith("Half seconds "):
                seconds = int(line.split()[-1])
            elif line.startswith("Seed "):
                if active:
                    raise ValueError(f"{path}: incomplete game")
                active = True
                seed = int(line.split()[1])
                outcomes = metrics = match = None
            elif line.startswith("OUTCOMES "):
                outcomes = json.loads(line.removeprefix("OUTCOMES "))
            elif line.startswith("METRICS "):
                metrics = json.loads(line.removeprefix("METRICS "))
            elif line.startswith("MATCH "):
                match = re.match(r"MATCH (\d+) start ([01]) goals (\d+)-(\d+) shots \[(\d+), (\d+)\]", line)
            elif line.startswith("FINAL "):
                if not active or not line.endswith("ended true") or not match or not outcomes or not metrics:
                    raise ValueError(f"{path}: invalid result")
                size, side, blue, red, a, b = map(int, match.groups())
                key = (size, seed, seconds, side)
                if key in games or len(metrics["shots"]) != a + b:
                    raise ValueError(f"{path}: duplicate fixture or inconsistent shot count {key}")
                games[key] = (a+b, sum(outcomes["on_target"]), sum(outcomes["blocks"]),
                              sum(outcomes["saves"]), blue+red,
                              sum(shot[5] < 2.6 for shot in metrics["shots"]))
                active = False
        if active:
            raise ValueError(f"{path}: unfinished fixture")
    return games


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--before", nargs="+", required=True, type=Path)
    parser.add_argument("--after", nargs="+", required=True, type=Path)
    args = parser.parse_args()
    old, new = read(args.before), read(args.after)
    if not old or old.keys() != new.keys() or any((*k[:3], 1-k[3]) not in old for k in old):
        parser.error("Both builds must contain both opening sides for the same seeds, durations and formats")
    print("size seed seconds opener | attempts on_target blocks saves goals marked (before -> after)")
    for key in sorted(old):
        print(*key, "|", *old[key], "->", *new[key])
    for label, games in [("before", old), ("after", new)]:
        total = list(map(sum, zip(*games.values())))
        print(label, *total, "on_target/attempts", f"{total[1]/total[0]:.1%}" if total[0] else "n/a")


if __name__ == "__main__":
    main()
