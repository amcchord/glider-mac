"""Select available Duo and iPad test devices, including model-specific runtimes."""
import json
import subprocess
import sys
import uuid


DUO = "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo"


def simctl(*args):
    return subprocess.check_output(["xcrun", "simctl", *args], text=True).strip()


def select_devices(devices, runtimes):
    installed = sorted(
        (r for r in runtimes if r.get("isAvailable") and ".iOS-" in r["identifier"]),
        key=lambda r: tuple(int(n) for n in r["version"].split(".")),
        reverse=True,
    )
    duo = tablet = None
    for runtime in installed:
        for device in devices.get(runtime["identifier"], []):
            if not device.get("isAvailable"):
                continue
            kind = device.get("deviceTypeIdentifier", "")
            if not duo and kind == DUO and device["name"] in ("iPhone Duo", "Glider Duo"):
                duo = device["udid"]
            if (not tablet and kind.startswith("com.apple.CoreSimulator.SimDeviceType.iPad-Pro")
                    and device["name"].startswith("iPad Pro")):
                tablet = device["udid"]
    if not tablet:
        sys.exit("No available companion iPad Pro for the hardware keyboard tests.")
    if not duo:
        for runtime in installed:
            if any(d["identifier"] == DUO for d in runtime.get("supportedDeviceTypes", [])):
                duo = simctl("create", "Glider Duo", DUO, runtime["identifier"])
                break
    if not duo:
        sys.exit("Install an iOS simulator runtime that supports iPhone Duo.")
    return uuid.UUID(duo), uuid.UUID(tablet)


if __name__ == "__main__":
    duo, tablet = select_devices(
        json.loads(simctl("list", "devices", "available", "-j"))["devices"],
        json.loads(simctl("list", "runtimes", "-j"))["runtimes"],
    )
    print(f"DUO_DEVICE={str(duo).upper()}")
    print(f"KEYBOARD_DEVICE={str(tablet).upper()}")
