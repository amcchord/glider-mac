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


def macbinary_resource_fork(path: str) -> bytes:
    """Extract the resource fork from a MacBinary II/III file."""
    import struct

    data = open(path, "rb").read()
    data_len = struct.unpack(">I", data[83:87])[0]
    rsrc_len = struct.unpack(">I", data[87:91])[0]
    start = 128 + ((data_len + 127) // 128) * 128
    return data[start:start + rsrc_len]


def extract_glider4() -> None:
    """Extract Glider 4.0 era artwork and sounds (used by imported houses)."""
    g4 = os.path.join(ROOT, "Reference", "Glider4")
    out = os.path.join(OUT, "Glider4")
    images_dir = os.path.join(out, "images")
    sounds_dir = os.path.join(out, "sounds")
    os.makedirs(images_dir, exist_ok=True)
    os.makedirs(sounds_dir, exist_ok=True)

    # Color artwork: object sheet (128), object masks (129), farm (130),
    # room backgrounds (198-209).
    rsrc = macbinary_resource_fork(os.path.join(g4, "Glider_405", "Color Art.bin"))
    rf = rsrcfork.ResourceFile(io.BytesIO(rsrc))
    n_pict = 0
    for rid, res in rf[b"PICT"].items():
        img = decode_pict(res.data)
        img.save(os.path.join(images_dir, f"{rid}.png"))
        n_pict += 1

    # Sounds (snd resources 1001-1030 in Rez text form).
    n_snd = 0
    for res in parse_rez_text(os.path.join(g4, "Glider_Sound_Files", "snd.r")):
        if res.type == "snd ":
            try:
                snd_to_wav(res.data, os.path.join(sounds_dir, f"{res.id}.wav"))
                n_snd += 1
            except Exception as exc:
                print(f"  glider4 snd {res.id} failed: {exc}")
    print(f"glider4: {n_pict} images, {n_snd} sounds")


def compose_glider4_pro_art() -> None:
    """Re-cut the Glider 4 sprite sheets into the Glider PRO sheet layout.

    The engine draws objects from fixed source rects within the PRO sheets
    (4000 blowers, 4001 furniture, ...). To give imported Glider 4 houses
    their era artwork, we start from the PRO sheets and paste the Glider 4
    art (and masks) into the slots the importer actually uses. The results
    are per-house image overrides placed in each imported house bundle.
    """
    from PIL import Image

    g4dir = os.path.join(OUT, "Glider4")
    prodir = os.path.join(g4dir, "pro")
    os.makedirs(prodir, exist_ok=True)
    main_images = os.path.join(OUT, "Images")

    sheet = Image.open(os.path.join(g4dir, "images", "128.png")).convert("RGBA")
    masks = Image.open(os.path.join(g4dir, "images", "129.png")).convert("RGBA")

    def crop(img, l, t, r, b):
        return img.crop((l, t, r, b))

    def paste_scaled(dest, art, box):
        l, t, r, b = box
        piece = art.resize((r - l, b - t), Image.LANCZOS)
        dest.paste(piece, (l, t))

    def compose(pro_id, pastes, extra=None):
        """pastes: list of (g4box, probox); writes pro_id.png and mask.
        extra: list of (art_image, mask_image, (x, y)) pasted verbatim."""
        base = Image.open(os.path.join(main_images, f"{pro_id}.png")).convert("RGBA")
        base_mask_path = os.path.join(main_images, f"{pro_id + 1000}.png")
        base_mask = None
        if os.path.exists(base_mask_path):
            base_mask = Image.open(base_mask_path).convert("RGBA")
        for g4box, probox in pastes:
            paste_scaled(base, crop(sheet, *g4box), probox)
            if base_mask is not None:
                paste_scaled(base_mask, crop(masks, *g4box), probox)
        for art, mask, origin in extra or []:
            base.paste(art, origin)
            if base_mask is not None:
                base_mask.paste(mask, origin)
        base.save(os.path.join(prodir, f"{pro_id}.png"))
        if base_mask is not None:
            base_mask.save(os.path.join(prodir, f"{pro_id + 1000}.png"))

    # Blower sheet: vents, ducts, fans, candle, flames. The Glider 4 candle
    # art (32x21) sits at the top of the PRO candle slot (32x30) so the
    # engine's flame anchor (left+14, top+7) still lines up.
    candle_slot = Image.new("RGBA", (32, 30), (255, 255, 255, 255))
    candle_slot.paste(crop(sheet, 112, 30, 144, 51), (0, 9))
    candle_mask_slot = Image.new("RGBA", (32, 30), (255, 255, 255, 255))
    candle_mask_slot.paste(crop(masks, 112, 30, 144, 51), (0, 9))
    compose(4000, [
        ((0, 111, 48, 124), (0, 0, 48, 11)),      # floor vent
        ((0, 84, 48, 96), (0, 11, 48, 22)),        # ceiling vent
        ((0, 97, 48, 110), (0, 37, 48, 52)),       # ceiling duct -> ceiling blower
        ((0, 206, 35, 261), (0, 69, 40, 124)),     # left fan
        ((0, 262, 35, 316), (0, 124, 40, 179)),    # right fan
        ((144, 189, 160, 201), (32, 179, 48, 194)),   # flame 1
        ((144, 202, 160, 214), (32, 194, 48, 209)),   # flame 2
        ((144, 215, 160, 227), (32, 209, 48, 224)),   # flame 3
        ((144, 189, 160, 201), (32, 224, 48, 239)),   # flame 4 (repeat)
        ((144, 202, 160, 214), (32, 239, 48, 254)),   # flame 5 (repeat)
    ], extra=[(candle_slot, candle_mask_slot, (0, 179))])

    # Furniture sheet: table top base, shelf bracket, waste basket.
    compose(4001, [
        ((48, 23, 112, 45), (0, 0, 64, 22)),       # table base
        ((192, 71, 208, 100), (0, 22, 16, 43)),    # shelf bracket
        ((448, 270, 511, 341), (0, 43, 64, 104)),  # waste basket
    ])

    # Bonus sheet: clock, paper, battery, bands, grease (right-facing).
    # The Glider 4 alarm clock takes an enlarged yellow-clock slot (32x28,
    # nearly its native 32x29) - the engine's rect override matches, and
    # clock-hand overlays are skipped for imported houses.
    compose(4002, [
        ((112, 0, 144, 29), (0, 42, 32, 70)),       # alarm clock -> yellow clock
        ((0, 125, 48, 146), (0, 127, 48, 148)),     # paper
        ((144, 55, 160, 81), (32, 0, 48, 25)),      # battery
        ((112, 52, 144, 75), (20, 70, 48, 93)),     # rubber bands
        ((112, 139, 144, 168), (0, 243, 32, 270)),  # grease standing
        ((112, 169, 144, 198), (0, 270, 32, 297)),  # grease falling 1
        ((112, 169, 144, 198), (0, 297, 32, 324)),  # grease falling 2
        ((112, 199, 144, 228), (32, 297, 64, 324)),  # grease fallen
    ])

    # Appliance sheet: shredder, toaster, outlet + spark frames.
    compose(4005, [
        ((48, 46, 112, 70), (0, 0, 73, 22)),        # shredder
        ((0, 147, 38, 174), (0, 22, 48, 49)),       # toaster
        ((160, 264, 192, 289), (64, 22, 80, 46)),   # outlet
        ((160, 290, 192, 315), (64, 46, 80, 70)),   # outlet spark 1
        ((160, 316, 192, 341), (64, 70, 80, 94)),   # outlet spark 2
        ((160, 290, 192, 315), (64, 94, 80, 118)),  # outlet spark 3
    ])

    # Toast frames.
    compose(4009, [((304, 84 + i * 32, 336, 115 + i * 32), (0, i * 29, 32, (i + 1) * 29)) for i in range(6)])

    # Ball (two frames from the one Glider 4 basketball).
    compose(4014, [
        ((112, 76, 144, 108), (0, 0, 32, 32)),
        ((112, 76, 144, 108), (0, 32, 32, 64)),
    ])

    # Drip frames (5 in Glider 4; repeat the last).
    compose(4015, [((192, 14 * i if i < 4 else 56, 208, 14 * i + 13 if i < 4 else 70), (0, i * 12, 16, (i + 1) * 12)) for i in range(6)])

    # Fish bowl (static) and leaping fish frames.
    compose(4016, [((112, 109, 144, 138), (0, 0, 36, 33))])
    compose(4017, [((144, 109 + 17 * (i % 4), 160, 125 + 17 * (i % 4)), (0, i * 16, 16, (i + 1) * 16)) for i in range(8)])

    # Named picts: guitar (with real mask), books, painting, stairs.
    guitar = crop(sheet, 48, 127, 112, 297).resize((64, 172), Image.LANCZOS)
    guitar.save(os.path.join(prodir, "3991.png"))
    crop(masks, 48, 127, 112, 297).resize((64, 172), Image.LANCZOS).save(os.path.join(prodir, "3911.png"))

    books = crop(sheet, 48, 71, 112, 126).resize((64, 51), Image.LANCZOS)
    books.save(os.path.join(prodir, "3964.png"))
    crop(masks, 48, 71, 112, 126).resize((64, 51), Image.LANCZOS).save(os.path.join(prodir, "3922.png"))

    def masked_rgba(box):
        """Crop art and bake the 1-bit mask into its alpha channel."""
        art = crop(sheet, *box).convert("RGBA")
        mask = crop(masks, *box).convert("L")
        alpha = mask.point(lambda v: 255 if v < 128 else 0)
        art.putalpha(alpha)
        return art

    # The painting has no entry in the mask sheet; it draws fine with white
    # treated as transparent (its frame and art contain no pure white).
    crop(sheet, 408, 53, 510, 146).save(os.path.join(prodir, "3100.png"))
    masked_rgba((112, 0, 144, 29)).save(os.path.join(prodir, "3101.png"))    # alarm clock
    # Stairs as standalone custom picts (161 x 254, from PICTs 198/199).
    up_full = Image.open(os.path.join(g4dir, "images", "198.png")).convert("RGBA")
    down_full = Image.open(os.path.join(g4dir, "images", "199.png")).convert("RGBA")
    up_full.save(os.path.join(prodir, "3102.png"))
    down_full.save(os.path.join(prodir, "3103.png"))

    # Room backgrounds: crop 342-tall Glider 4 rooms to the 322-tall PRO
    # playfield (13 px off the top so the floor lands on the PRO floor line).
    for back_id in range(200, 210):
        src = os.path.join(g4dir, "images", f"{back_id}.png")
        if not os.path.exists(src):
            continue
        img = Image.open(src).convert("RGBA")
        img.crop((0, 13, 512, 335)).save(os.path.join(prodir, f"{3000 + back_id - 200}.png"))

    print(f"glider4 pro-layout art composed in {prodir}")


if __name__ == "__main__":
    extract_main_resources()
    extract_houses()
    extract_glider4()
    compose_glider4_pro_art()
