"""Summarize matched regulation halves, excluding overtime and shootouts."""
import argparse
import json
from collections import Counter, defaultdict
from pathlib import Path

from compare_shot_trials import read


def summarize(paths):
    fixtures = read(paths)
    if not fixtures or len({(k[0], k[2]) for k in fixtures}) != 1:
        raise ValueError("Use one format and half duration per comparison")
    for size, seed, seconds, side in fixtures:
        if (size, seed, seconds, 1-side) not in fixtures:
            raise ValueError(f"Missing opposite opener for {seed}")
    groups = defaultdict(Counter)
    for path in paths:
        for line in path.read_text(encoding="utf-8-sig").splitlines():
            if line.startswith("OUTCOMES "):
                totals = json.loads(line[9:])
            if not line.startswith("METRICS "):
                continue
            data = json.loads(line[8:])
            outcomes = Counter(c["outcome"] for c in data["contacts"])
            checks = {"blocks": outcomes["block"], "saves": outcomes["save"],
                      "on_target": outcomes["save"] + outcomes["goal"]}
            if any(sum(totals[k]) != v for k, v in checks.items()):
                raise ValueError(f"{path}: inconsistent shot outcomes")
            for shot, c in zip(data["shots"], data["contacts"], strict=True):
                if shot[1] > 2:
                    continue
                band = "near" if c["distance"] < 6 else "mid" if c["distance"] < 10 else "far"
                pressure = "pressured" if c["pressure"] >= 0.25 else "light"
                keeper = "keeper under 2m" if c["keeper_depth"] < 2 else "keeper 2m+"
                for group in ("all", band, pressure, keeper, f"team {shot[0]}"):
                    groups[group][c["outcome"]] += 1
    print(len(fixtures), "games | group, shots, blocks, saves, goals, save share on target")
    for group, counts in sorted(groups.items()):
        targets = counts["save"] + counts["goal"]
        share = f"{counts['save']/targets:.1%}" if targets else "n/a"
        print(group, sum(counts.values()), counts["block"], counts["save"], counts["goal"], share)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", type=Path, nargs="+")
    summarize(parser.parse_args().logs)
