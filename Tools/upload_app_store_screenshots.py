#!/usr/bin/env python3
"""Upload PNG screenshots to a draft localization, without submitting the app.

Identical completed uploads are reused; existing unrelated screenshots are preserved.
"""
import argparse
import hashlib
import struct
import time
import urllib.request
from pathlib import Path

from app_store_connect import AppStoreConnect


def upload(client, set_id, path, existing):
    content = path.read_bytes()
    checksum = hashlib.md5(content).hexdigest()
    matches = [x for x in existing if x["attributes"]["fileName"] == path.name]
    if matches:
        resource = matches[0]
        attributes = resource["attributes"]
        state = attributes["assetDeliveryState"]["state"]
        if attributes.get("sourceFileChecksum") == checksum and state == "COMPLETE":
            print(f"Already complete: {path.name}", flush=True)
            return resource["id"]
        raise RuntimeError(f"Existing {path.name} differs or is incomplete ({state}); inspect it before replacing.")
    resource = client.request("POST", "/v1/appScreenshots", {"data": {
        "type": "appScreenshots",
        "attributes": {"fileName": path.name, "fileSize": len(content)},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}
    }})["data"]
    for operation in resource["attributes"]["uploadOperations"]:
        offset = operation["offset"]
        payload = content[offset:offset + operation["length"]]
        headers = {item["name"]: item["value"] for item in operation["requestHeaders"]}
        request = urllib.request.Request(operation["url"], data=payload, headers=headers, method=operation["method"])
        # Only screenshot bytes and Apple's upload headers go to the asset host.
        # Never forward the App Store Connect bearer token to this URL.
        try:
            with urllib.request.urlopen(request, timeout=90) as response:
                response.read()
        except Exception:
            raise RuntimeError(f"Asset transfer failed for {path.name}; inspect screenshot {resource['id']}.") from None
    client.patch("appScreenshots", resource["id"], {"uploaded": True, "sourceFileChecksum": checksum})
    print(f"Uploaded: {path.name} ({resource['id']})", flush=True)
    return resource["id"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("localization_id")
    parser.add_argument("display_type", choices=["APP_IPHONE_67", "APP_IPAD_PRO_3GEN_129"])
    parser.add_argument("directory", type=Path)
    args = parser.parse_args()
    paths = sorted(args.directory.glob("*.png"))
    if not 1 <= len(paths) <= 10:
        parser.error("Expected 1–10 PNG screenshots")
    expected = (2868, 1320)
    if args.display_type == "APP_IPAD_PRO_3GEN_129":
        expected = (2752, 2064)
    for path in paths:
        data = path.read_bytes()
        if data[:8] != b"\x89PNG\r\n\x1a\n" or struct.unpack(">II", data[16:24]) != expected:
            parser.error(f"{path}: expected {expected} PNG pixels")
    client = AppStoreConnect()
    localization = client.get(f"/v1/appStoreVersionLocalizations/{args.localization_id}", include="appStoreVersion")
    parent = next(x for x in localization["included"] if x["type"] == "appStoreVersions")
    if parent["attributes"]["appStoreState"] != "PREPARE_FOR_SUBMISSION":
        parser.error("Only PREPARE_FOR_SUBMISSION versions are supported")
    sets = client.get(f"/v1/appStoreVersionLocalizations/{args.localization_id}/appScreenshotSets")["data"]
    matches = [x for x in sets if x["attributes"]["screenshotDisplayType"] == args.display_type]
    if matches:
        screenshot_set = matches[0]
    else:
        screenshot_set = client.request("POST", "/v1/appScreenshotSets", {"data": {
            "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": args.display_type},
            "relationships": {"appStoreVersionLocalization": {"data": {
                "type": "appStoreVersionLocalizations", "id": args.localization_id
            }}}
        }})["data"]
    set_id = screenshot_set["id"]
    existing = client.get(f"/v1/appScreenshotSets/{set_id}/appScreenshots", limit=200)["data"]
    names = {x["attributes"]["fileName"] for x in existing}
    if len(existing) + sum(p.name not in names for p in paths) > 10:
        parser.error("Uploads would exceed the 10-screenshot limit")
    ids = [upload(client, set_id, path, existing) for path in paths]
    deadline = time.monotonic() + 240
    while True:
        screenshots = client.get(f"/v1/appScreenshotSets/{set_id}/appScreenshots", limit=200)["data"]
        managed = [x for x in screenshots if x["id"] in ids]
        states = [x["attributes"]["assetDeliveryState"]["state"] for x in managed]
        if len(managed) == len(ids) and all(state == "COMPLETE" for state in states):
            break
        if "FAILED" in states or time.monotonic() > deadline:
            raise RuntimeError(f"Screenshot processing did not complete: {states}")
        print(f"Apple processing: {states}", flush=True)
        time.sleep(10)
    # Preserve other screenshots and arrange this batch in filename order.
    order = ids + [x["id"] for x in screenshots if x["id"] not in ids]
    client.request("PATCH", f"/v1/appScreenshotSets/{set_id}/relationships/appScreenshots", {
        "data": [{"type": "appScreenshots", "id": value} for value in order]
    })
    print(f"Verified {len(ids)} completed screenshots in {args.display_type}.")


if __name__ == "__main__":
    main()
