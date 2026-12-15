"""Build and validate an unsigned Android bundle from Godot's release APK."""
import argparse
from pathlib import Path
import re
import subprocess
import tempfile
from zipfile import ZipFile, ZIP_STORED
import json


def build(apk, output, aapt2, java, bundletool):
    with tempfile.TemporaryDirectory() as temp:
        proto = Path(temp) / "proto.apk"
        base = Path(temp) / "base.zip"
        config = Path(temp) / "config.json"
        # Godot can strip the optional themed launcher XML but leave its resource ID.
        source = Path(temp) / "resources.apk"
        icons = "res/mipmap-anydpi-v26/"
        with ZipFile(apk) as original, ZipFile(source, "w") as archive:
            for name in original.namelist():
                if name.startswith("res/") or name in ("resources.arsc", "AndroidManifest.xml"):
                    archive.writestr(name, original.read(name))
            if icons + "themed_icon.xml" not in original.namelist():
                archive.writestr(icons + "themed_icon.xml", original.read(icons + "icon.xml"))
        subprocess.run([aapt2, "convert", "--output-format", "proto", "-o", proto, source], check=True)
        with ZipFile(proto) as resources, ZipFile(apk) as original, ZipFile(base, "w") as module:
            for name in resources.namelist():
                if name == "AndroidManifest.xml":
                    module.writestr("manifest/" + name, resources.read(name))
                elif name == "resources.pb" or name.startswith("res/"):
                    module.writestr(name, resources.read(name))
            stored = set()
            for info in original.infolist():
                name = info.filename
                if info.is_dir() or name.startswith("res/") or name in ("AndroidManifest.xml", "resources.arsc"):
                    continue
                if re.fullmatch(r"META-INF/(MANIFEST.MF|.*\.(SF|RSA|DSA|EC))", name, re.I):
                    continue
                if re.fullmatch(r"classes\d*\.dex", name):
                    dest = "dex/" + name
                elif name.startswith(("assets/", "lib/")):
                    dest = name
                    if info.compress_type == ZIP_STORED:
                        stored.add(name)
                else:
                    dest = "root/" + name
                module.writestr(dest, original.read(info))
        config.write_text(json.dumps({"compression": {"uncompressedGlob": sorted(stored)}}))
        cmd = [java, "-jar", bundletool]
        subprocess.run(cmd + ["build-bundle", f"--modules={base}", f"--config={config}",
                              f"--output={output}", "--overwrite"], check=True)
        subprocess.run(cmd + ["validate", f"--bundle={output}"], check=True)
        with ZipFile(output) as bundle, ZipFile(apk) as source:
            for info in source.infolist():
                if info.filename.startswith(("assets/", "lib/")) and not info.is_dir():
                    if bundle.getinfo("base/" + info.filename).CRC != info.CRC:
                        raise ValueError(info.filename)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("apk")
    parser.add_argument("output")
    parser.add_argument("--aapt2", default="aapt2")
    parser.add_argument("--java", default="java")
    parser.add_argument("--bundletool", required=True)
    build(**vars(parser.parse_args()))
