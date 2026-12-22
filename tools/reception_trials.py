"""Check complete 11v11 variant pairs and summarize first-touch opportunities."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path

from chance_trials import read_batch


def load(paths):
    games = {}
    for path in paths:
        rows = read_batch(path)
        lines = path.read_text(encoding="utf-8-sig").splitlines()
        (variant,) = [s.split()[1] for s in lines if s.startswith("Variant ") and s.endswith("batch false")]
        reports = [json.loads(s[8:]) for s in lines if s.startswith("METRICS ")]
        for ((size, duration, seed, side), row), report in zip(rows, reports, strict=True):
            if size != 11 or variant not in ("normal","kits","order"):
                raise ValueError(path)
            key = (variant, duration, seed, side)
            if key in games:
                raise ValueError(f"Duplicate {key}")
            for slot, stats in report["receptions"].items():
                if not (int(slot)//size == stats["team"] and
                        0 <= stats["first"] <= stats["reached"] <= stats["targeted"] and
                        stats["first"] <= stats["controlled"] <= stats["targeted"] - stats["cut"]):
                    raise ValueError(f"{path} slot {slot}: {stats}")
            games[key] = row, report
    return games


def summarize(games):
    roles = defaultdict(Counter)
    variants = {key[0] for key in games}
    if not {"normal", "order"} <= variants:
        raise ValueError("Both control and reordered games are required")
    for variant in ("normal", "kits", "order"):
        if variant not in variants:
            continue
        totals = Counter()
        attempts = [0, 0]
        matched = mirrored = 0
        for settings in sorted({k[1:] for k in games}):
            row, metrics = games[(variant,) + settings]
            matched += (row, metrics) == games[("normal",) + settings]
            duration, seed, opener = settings
            opposite, _ = games["normal", duration, seed, 1-opener]
            if all(abs(v - opposite[i ^ 1]) < 0.0001 for i, v in enumerate(row)):
                mirrored += 1
            for team in (0, 1):
                attempts[team] += row[6+team]
            for stats in metrics["receptions"].values():
                values = {k: stats[k] for k in ("first","reached","controlled","targeted","cut")}
                totals.update(values)
                if variant == "normal":
                    roles[stats["role"]].update(values)
        print(variant, "identical to control", matched, "mirrored totals", mirrored, "shots", attempts, dict(totals))
    for role, stats in sorted(roles.items()):
        print(role, *[stats[k] for k in ("first","reached","controlled","targeted","cut")])


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", type=Path, nargs="+")
    summarize(load(parser.parse_args().logs))
