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


def extract_air_patterns() -> None:
    """Decode the Glider 4 'ppat' air patterns (128 vertical, 129 horizontal)
    into tiling PNGs used by the Show Airflow option (Images/9128, 9129)."""
    import struct
    from PIL import Image

    res = parse_rez_text(os.path.join(ROOT, "Reference", "Glider4", "Glider_405", "Glider.r"))
    ppats = {r.id: r.data for r in res if r.type == "ppat"}
    images_dir = os.path.join(OUT, "Images")
    for rid, data in sorted(ppats.items()):
        _, pat_map, pat_data = struct.unpack(">hII", data[0:10])
        pm = data[pat_map:pat_map + 50]
        row_bytes = struct.unpack(">H", pm[4:6])[0] & 0x3FFF
        top, left, bottom, right = struct.unpack(">hhhh", pm[6:14])
        pixel_size = struct.unpack(">h", pm[32:34])[0]
        pm_table = struct.unpack(">I", pm[42:46])[0]
        w, h = right - left, bottom - top
        ct_size = struct.unpack(">h", data[pm_table + 6:pm_table + 8])[0]
        clut = {}
        for i in range(ct_size + 1):
            off = pm_table + 8 + i * 8
            value, r_, g_, b_ = struct.unpack(">HHHH", data[off:off + 8])
            clut[value] = (r_ >> 8, g_ >> 8, b_ >> 8)
        img = Image.new("RGBA", (w, h))
        pixels = data[pat_data:pat_data + row_bytes * h]
        for y in range(h):
            row = pixels[y * row_bytes:(y + 1) * row_bytes]
            for x in range(w):
                if pixel_size == 2:
                    val = (row[x // 4] >> (6 - 2 * (x % 4))) & 3
                elif pixel_size == 4:
                    val = (row[x // 2] >> (4 - 4 * (x % 2))) & 0xF
                elif pixel_size == 1:
                    val = (row[x // 8] >> (7 - (x % 8))) & 1
                else:
                    val = row[x]
                r_, g_, b_ = clut.get(val, (255, 255, 255))
                # The original paints these transparent-pen: white pattern
                # pixels leave the wall untouched.
                a_ = 0 if (r_, g_, b_) == (255, 255, 255) else 255
                img.putpixel((x, y), (r_, g_, b_, a_))
        img.save(os.path.join(images_dir, f"{9000 + rid}.png"))
    print(f"air patterns: {sorted(ppats.keys())}")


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

    def widen(img, width, fill):
        if img.width >= width:
            return img
        canvas = Image.new("RGBA", (width, img.height), fill)
        canvas.paste(img, (0, 0))
        return canvas

    def compose(pro_id, pastes, canvas_width=None):
        """pastes: list of (g4box, probox); writes pro_id.png and mask."""
        base = Image.open(os.path.join(main_images, f"{pro_id}.png")).convert("RGBA")
        base_mask_path = os.path.join(main_images, f"{pro_id + 1000}.png")
        base_mask = None
        if os.path.exists(base_mask_path):
            base_mask = Image.open(base_mask_path).convert("RGBA")
        if canvas_width:
            base = widen(base, canvas_width, (0, 0, 0, 255))
            if base_mask is not None:
                base_mask = widen(base_mask, canvas_width, (255, 255, 255, 255))
        for g4box, probox in pastes:
            paste_scaled(base, crop(sheet, *g4box), probox)
            if base_mask is not None:
                paste_scaled(base_mask, crop(masks, *g4box), probox)
        base.save(os.path.join(prodir, f"{pro_id}.png"))
        if base_mask is not None:
            base_mask.save(os.path.join(prodir, f"{pro_id + 1000}.png"))

    # Blower sheet: vents, ducts, fans, candle, flames. The Glider 4 candle
    # art (32x21) is pasted unscaled; the engine uses a 32x21 rect override
    # for it in imported houses.
    compose(4000, [
        ((0, 111, 48, 124), (0, 0, 48, 11)),      # floor vent
        ((0, 84, 48, 96), (0, 11, 48, 22)),        # ceiling vent
        ((0, 97, 48, 110), (0, 37, 48, 52)),       # ceiling duct -> ceiling blower
        ((0, 206, 35, 261), (0, 69, 40, 124)),     # left fan
        ((0, 262, 35, 316), (0, 124, 40, 179)),    # right fan
        ((112, 30, 144, 51), (0, 179, 32, 200)),   # candle (unscaled 32x21)
        ((144, 189, 160, 201), (32, 179, 48, 194)),   # flame 1
        ((144, 202, 160, 214), (32, 194, 48, 209)),   # flame 2
        ((144, 215, 160, 227), (32, 209, 48, 224)),   # flame 3
        ((144, 189, 160, 201), (32, 224, 48, 239)),   # flame 4 (repeat)
        ((144, 202, 160, 214), (32, 239, 48, 254)),   # flame 5 (repeat)
    ])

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
        # Preserve G4's native 32x29 grease frames in an added column. The
        # engine uses these for imported houses instead of PRO's 32x27,
        # horizontally-shifted spill animation.
        ((112, 139, 144, 168), (88, 0, 120, 29)),   # standing
        ((112, 169, 144, 198), (88, 29, 120, 58)),  # falling
        ((112, 199, 144, 228), (88, 58, 120, 87)),  # fallen
    ], canvas_width=120)

    # Appliance sheet: shredder, toaster, the outlet frames at native
    # 32x25 size, and the tea kettle (41x30, takes over the coffee slot via
    # a rect override) and Mac (45x58, macTsh srcRect 256,209,301,267) in an
    # added column. Canvas widens from 80 to 128.
    compose(4005, [
        ((48, 46, 112, 70), (0, 0, 73, 22)),        # shredder
        ((0, 147, 38, 174), (0, 22, 48, 49)),       # toaster
        ((160, 264, 192, 289), (80, 22, 112, 47)),  # outlet
        ((160, 290, 192, 315), (80, 47, 112, 72)),  # outlet spark 1
        ((160, 316, 192, 341), (80, 72, 112, 97)),  # outlet spark 2
        ((160, 290, 192, 315), (80, 97, 112, 122)),  # outlet spark 3
        ((0, 175, 41, 205), (80, 122, 121, 152)),   # tea kettle
        ((256, 209, 301, 267), (80, 152, 125, 210)),  # Mac (unscaled 45x58)
    ], canvas_width=128)

    # Transport sheet: the ceiling-transport slot carries the Glider 4
    # ceiling duct art (off ducts import as suction transports).
    compose(4008, [
        ((0, 97, 48, 110), (0, 16, 48, 29)),  # ceiling duct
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

    # Switch sheet: the Glider 4 light switch, thermostat and power switch
    # in an added column. The PRO switch sheet has no separate mask
    # resource, so the Glider 4 masks are baked into the alpha channel
    # (the engine's plain-image drawing composites alpha).
    switch_base = Image.open(os.path.join(main_images, "4003.png")).convert("RGBA")
    switch_base = widen(switch_base, 52, (0, 0, 0, 0))
    switch_base.paste(masked_rgba((142, 0, 160, 26)), (32, 0))     # light switch
    switch_base.paste(masked_rgba((144, 27, 162, 54)), (32, 26))   # thermostat
    switch_base.paste(masked_rgba((144, 82, 162, 108)), (32, 53))  # power switch
    switch_base.save(os.path.join(prodir, "4003.png"))

    # The painting is drawn fully opaque in Glider 4 (plain CopyBits);
    # export it as RGBA with a solid alpha channel so the engine keeps it.
    painting = crop(sheet, 408, 53, 510, 146).convert("RGBA")
    painting.putalpha(255)
    painting.save(os.path.join(prodir, "3100.png"))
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
    extract_air_patterns()
    compose_glider4_pro_art()
