#!/usr/bin/env python3
"""Extract Glider PRO assets from the GPL source release into app resources.

Outputs (under GliderApp/Resources/):
  Images/<id>.png          - all PICT resources from Glider PRO.r
  Sounds/<id>.wav          - all snd resources from Glider PRO.r
  Houses/<Name>.glider-house/
      house.dat            - original house data fork (binary house format)
      images/<id>.png      - the house's custom PICT resources
      sounds/<id>.wav      - the house's custom snd resources
      bounds.json          - the house's bnds resources (room edge open flags)

Idempotent: re-running overwrites previous output.
"""

import io
import json
import os
import shutil
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import rsrcfork

from glidertools.binhex import decode_binhex
from glidertools.pict import decode_pict
from glidertools.rez import parse_rez_text
from glidertools.snd import snd_to_wav

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GLIDER_PRO = os.path.join(ROOT, "Reference", "GliderPRO")
OUT = os.path.join(ROOT, "GliderApp", "GameAssets")


def extract_main_resources() -> None:
    images_dir = os.path.join(OUT, "Images")
    sounds_dir = os.path.join(OUT, "Sounds")
    os.makedirs(images_dir, exist_ok=True)
    os.makedirs(sounds_dir, exist_ok=True)

    resources = parse_rez_text(os.path.join(GLIDER_PRO, "Glider PRO.r"))
    pict_fail = []
    names = {}
    for res in resources:
        if res.type == "PICT":
            try:
                img = decode_pict(res.data)
                img.save(os.path.join(images_dir, f"{res.id}.png"))
                if res.name:
                    names[str(res.id)] = res.name
            except Exception as exc:
                pict_fail.append((res.id, str(exc)))
        elif res.type == "snd ":
            try:
                snd_to_wav(res.data, os.path.join(sounds_dir, f"{res.id}.wav"))
            except Exception as exc:
                pict_fail.append((res.id, str(exc)))
    with open(os.path.join(images_dir, "names.json"), "w") as f:
        json.dump(names, f, indent=1, sort_keys=True)
    if pict_fail:
        print("FAILURES:", pict_fail)
        sys.exit(1)
    n_img = len([f for f in os.listdir(images_dir) if f.endswith(".png")])
    n_snd = len([f for f in os.listdir(sounds_dir) if f.endswith(".wav")])
    print(f"main resources: {n_img} images, {n_snd} sounds")


def extract_houses() -> None:
    houses_src = os.path.join(GLIDER_PRO, "Houses")
    houses_out = os.path.join(OUT, "Houses")
    os.makedirs(houses_out, exist_ok=True)

    for fname in sorted(os.listdir(houses_src)):
        if not fname.endswith(".binhex"):
            continue
        path = os.path.join(houses_src, fname)
        name, ftype, creator, data_fork, rsrc_fork = decode_binhex(path)
        base = fname[: -len(".binhex")]
        bundle = os.path.join(houses_out, base + ".glider-house")
        if os.path.exists(bundle):
            shutil.rmtree(bundle)
        os.makedirs(bundle)
        with open(os.path.join(bundle, "house.dat"), "wb") as f:
            f.write(data_fork)

        n_pict = n_snd = 0
        bounds: dict[str, list[int]] = {}
        if rsrc_fork:
            rf = rsrcfork.ResourceFile(io.BytesIO(rsrc_fork))
            if b"PICT" in rf:
                img_dir = os.path.join(bundle, "images")
                os.makedirs(img_dir, exist_ok=True)
                for rid, res in rf[b"PICT"].items():
                    img = decode_pict(res.data)
                    img.save(os.path.join(img_dir, f"{rid}.png"))
                    n_pict += 1
            if b"snd " in rf:
                snd_dir = os.path.join(bundle, "sounds")
                os.makedirs(snd_dir, exist_ok=True)
                for rid, res in rf[b"snd "].items():
                    try:
                        snd_to_wav(res.data, os.path.join(snd_dir, f"{rid}.wav"))
                        n_snd += 1
                    except Exception as exc:
                        print(f"  {base}: snd {rid} failed: {exc}")
            if b"bnds" in rf:
                for rid, res in rf[b"bnds"].items():
                    bounds[str(rid)] = list(res.data[:4])
        if bounds:
            with open(os.path.join(bundle, "bounds.json"), "w") as f:
                json.dump(bounds, f, indent=1, sort_keys=True)
        print(f"house {base}: data={len(data_fork)} picts={n_pict} snds={n_snd} bnds={len(bounds)}")


if __name__ == "__main__":
    extract_main_resources()
    extract_houses()
