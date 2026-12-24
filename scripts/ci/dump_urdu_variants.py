#!/usr/bin/env python3
"""Prints what the iPhone's own Urdu keyboard offers when a key is held: the "variants" lists in
the simulator runtime's TextInput bundles. Only reads and prints."""
import glob
import os
import json
import plistlib
import subprocess

# Asking simctl first also mounts the runtimes' disk images.
LISTED = json.loads(subprocess.run(
    ["xcrun", "simctl", "list", "runtimes", "--json"], capture_output=True, text=True, check=True).stdout)["runtimes"]
ROOTS = [r["runtimeRoot"] for r in LISTED if r.get("runtimeRoot") and "iOS" in r.get("name", "")] or glob.glob("/Library/Developer/CoreSimulator/Volumes/*/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS*.simruntime/Contents/Resources/RuntimeRoot") \
    + glob.glob("/Library/Developer/CoreSimulator/Profiles/Runtimes/iOS*.simruntime/Contents/Resources/RuntimeRoot")


def show(value, depth=0):
    if isinstance(value, dict):
        for key in sorted(value, key=str):
            item = value[key]
            if isinstance(item, (dict, list)) and not (isinstance(item, list) and all(isinstance(x, (str, int)) for x in item)):
                print("  " * depth + f"{key!s}:")
                show(item, depth + 1)
            else:
                print("  " * depth + f"{key!s} = {item!r}")
    elif isinstance(value, list):
        for item in value:
            show(item, depth + 1)
    else:
        print("  " * depth + repr(value))


print("Runtimes:", ROOTS, [(r.get("name"), r.get("bundlePath"), r.get("runtimeRoot")) for r in LISTED])
for root in ROOTS:
    seen = set()
    for folder, _, files in os.walk(root):
        for name in files:
            path = os.path.join(folder, name)
            urdu = "TextInput_ur" in path or "-ur" in name or "_ur" in name or "Urdu" in name
            variants = any(word in name.lower() for word in ("variant", "accent"))
            if not (urdu or variants) and name.endswith(".plist"):
                # Lists kept under another name: any plist with "Roman-Accent" and an Urdu letter.
                try:
                    data = open(path, "rb").read(2_000_000)
                except OSError:
                    continue
                urdu = b"Roman-Accent" in data and ("\u06d2".encode() in data or "\u06d2".encode("utf-16-be") in data)
            if not (urdu or variants) or os.path.realpath(path) in seen:
                continue
            seen.add(os.path.realpath(path))
            size = os.path.getsize(path)
            print(f"FILE {path[len(root):]} ({size})")
            if name.endswith(".plist") and size < 400_000 and (urdu or "ur" in name):
                try:
                    show(plistlib.load(open(path, "rb")), 1)
                except Exception as error:
                    print("  unreadable:", error)
