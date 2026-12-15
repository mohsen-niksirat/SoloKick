"""Analyze the PAIR records from test/paired_attacks.gd."""
import argparse
import json
from pathlib import Path
from statistics import mean, stdev
from math import sqrt


def report(path):
    records = [json.loads(row[5:]) for row in path.read_text(encoding="utf8").splitlines()
               if row.startswith("PAIR ")]
    if not records or len({r["size"] for r in records}) != 1:
        raise ValueError("Expected a single team size")
    fixtures = {(r["trial"], r["start"]): r for r in records}
    if len(fixtures) != len(records) or any((n, 1-side) not in fixtures for n, side in fixtures):
        raise ValueError("Missing or duplicate reverse fixture")
    print(path.name, records[0]["size"], "players per team,", len(records)//2, "pairs")
    for key in ("shots", "chances", "goal", "entries", "passes", "links", "lost", "control"):
        print(key, [sum(r[key][t] for r in records) for t in (0, 1)])
    print("mean defender depth", [round(mean(r["line"][t] for r in records),2) for t in (0,1)])
    print("thirds (ticks)", [[sum(r["zones"][t][z] for r in records) for z in range(3)] for t in (0,1)])
    for key in ("shots", "goal"):
        diffs = [mean(fixtures[n,s][key][0]-fixtures[n,s][key][1] for s in (0,1))
                 for n,side in fixtures if side == 0]
        if len(diffs)>1:
            margin = 1.96 * stdev(diffs) / sqrt(len(diffs))
            print(key, "blue - red per fixture (approx. 95% interval)",
                  round(mean(diffs),3), "+/-", round(margin,3))
    print("most turnovers (trial, starting team)", max(fixtures,key=lambda k:sum(fixtures[k]["lost"])))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs", type=Path, nargs="+")
    for log in parser.parse_args().logs:
        report(log)
