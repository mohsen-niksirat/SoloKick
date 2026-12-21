"""Collect only the FBX inputs for the local keeper animation bake."""
import argparse
from pathlib import Path, PurePosixPath
import re
import tarfile


def collect(package: Path, destination: Path) -> None:
    tool = Path(__file__).with_name("retarget_football.gd").read_text(encoding="utf-8")
    table = tool.split("const KEEPER = {", 1)[1].split("}", 1)[0]
    required = {name + ".fbx" for name in re.findall(r'\[\s*"([A-Za-z0-9]+)"', table)}
    if not required:
        raise ValueError("Missing keeper bake table")
    sources = {}
    with tarfile.open(package) as archive:
        members = {item.name: item for item in archive if item.isfile()}
        for path, member in members.items():
            if not path.endswith("/pathname"):
                continue
            asset = archive.extractfile(member).read().splitlines()[0].decode("utf-8")
            name = PurePosixPath(asset).name
            if name not in required or "goalkeeper" not in asset.lower():
                continue
            if name in sources:
                raise ValueError(f"Ambiguous source for {name}")
            sources[name] = members[path.removesuffix("pathname") + "asset"]
        missing = required.difference(sources)
        if missing:
            raise ValueError(f"Missing FBX files {sorted(missing)}")
        destination.mkdir(parents=True, exist_ok=True)
        for name, member in sources.items():
            target = destination / name
            data = archive.extractfile(member).read()
            if target.exists() and target.read_bytes() != data:
                raise FileExistsError(target)
            if not target.exists():
                target.write_bytes(data)
    print(f"Verified {len(sources)} keeper FBX files")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    collect(args.package, args.destination)
