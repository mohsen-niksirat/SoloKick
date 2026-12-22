"""Compare regulation_check logs by actual half opener, across mirrored fixtures."""
import json
import sys
from collections import defaultdict
from pathlib import Path

from chance_trials import read_batch


def summarize(paths):
    totals = defaultdict(lambda: [0] * 11)
    seen = set()
    for path in paths:
        matches = read_batch(path)
        records = [json.loads(line[8:]) for line in Path(path).read_text(
            encoding="utf-8-sig").splitlines() if line.startswith("METRICS ")]
        for (key, _), metrics in zip(matches, records, strict=True):
            if key in seen:
                raise ValueError(f"Duplicate match {key}")
            seen.add(key)
            size, duration, _, starter = key
            row = totals[size, duration]
            row[0] += 1
            shots = [0, 0]
            for team, half, *_ in metrics["shots"]:
                if half not in (1, 2) or team not in (0, 1):
                    raise ValueError(f"Invalid shot in {path}")
                opener = starter if half == 1 else 1 - starter
                row[1 + int(team != opener)] += 1
                shots[team] += 1
                row[9 + int(team != starter)] += 1
            row[3] += abs(shots[0] - shots[1])
            row[4] += int(min(shots) == 0 and max(shots) > 0)
            row[5] += int(max(shots) == 0)
            for receiver in metrics["receptions"].values():
                for index, field in enumerate(("targeted", "controlled", "cut"), 6):
                    row[index] += receiver[field]
    return totals


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit("Supply one mirrored regulation log per seed and team size")
    print("size half games opener other avg_gap one_sided no_shots targets won cut starter opponent")
    for (size, duration), row in sorted(summarize(sys.argv[1:]).items()):
        row[3] = round(row[3] / row[0], 2)
        print(size, duration, *row)
