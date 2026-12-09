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
        target_size = (r - l, b - t)
        if art.size == target_size:
            piece = art
        else:
            piece = art.resize(target_size, Image.NEAREST)
        dest.paste(piece, (l, t))

    def widen(img, width, fill):
        if img.width >= width:
            return img
        canvas = Image.new("RGBA", (width, img.height), fill)
        canvas.paste(img, (0, 0))
        return canvas

    def match_height(img, height, fill):
        if img.height >= height:
            return img
        canvas = Image.new("RGBA", (img.width, height), fill)
        canvas.paste(img, (0, 0))
        return canvas

    def compose(pro_id, pastes, canvas_width=None):
        """pastes: list of (g4box, probox); writes pro_id.png and mask."""
        base = Image.open(os.path.join(main_images, f"{pro_id}.png")).convert("RGBA")
        base_mask_path = os.path.join(main_images, f"{pro_id + 1000}.png")
        base_mask = None
        if os.path.exists(base_mask_path):
            base_mask = Image.open(base_mask_path).convert("RGBA")
            if base_mask.height < base.height:
                base_mask = match_height(base_mask, base.height, (255, 255, 255, 255))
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

    def compose_fresh(pro_id, size, pastes):
        """Build a clean native-size Glider 4 sheet and 1-bit mask pair."""
        base = Image.new("RGBA", size, (255, 255, 255, 255))
        base_mask = Image.new("RGBA", size, (255, 255, 255, 255))
        for g4box, probox in pastes:
            paste_scaled(base, crop(sheet, *g4box), probox)
            paste_scaled(base_mask, crop(masks, *g4box), probox)
        base.save(os.path.join(prodir, f"{pro_id}.png"))
        base_mask.save(os.path.join(prodir, f"{pro_id + 1000}.png"))

    # Blower sheet: keep PRO-slot NEAREST pastes for compatibility and place
    # native unscaled Glider 4 vents, ducts, fans, and 16x12 candle flames in
    # the added column (x=48..96) referenced by applyGlider4Overrides.
    compose(4000, [
        ((0, 111, 48, 124), (0, 0, 48, 11)),      # floor vent (legacy slot)
        ((0, 84, 48, 96), (0, 11, 48, 22)),        # ceiling vent (legacy slot)
        ((0, 97, 48, 110), (0, 37, 48, 52)),       # ceiling duct (legacy slot)
        ((0, 206, 35, 261), (0, 69, 40, 124)),     # left fan (legacy slot)
        ((0, 262, 35, 316), (0, 124, 40, 179)),    # right fan (legacy slot)
        ((112, 30, 144, 51), (0, 179, 32, 200)),   # candle (unscaled 32x21)
        ((144, 189, 160, 201), (32, 179, 48, 194)),   # flame 1 (legacy slot)
        ((144, 202, 160, 214), (32, 194, 48, 209)),   # flame 2 (legacy slot)
        ((144, 215, 160, 227), (32, 209, 48, 224)),   # flame 3 (legacy slot)
        ((144, 189, 160, 201), (32, 224, 48, 239)),   # flame 4 (legacy slot)
        ((144, 202, 160, 214), (32, 239, 48, 254)),   # flame 5 (legacy slot)
        # Native unscaled column (x=48..96)
        ((0, 111, 48, 124), (48, 0, 96, 13)),      # floor vent (48x13)
        ((0, 84, 48, 96), (48, 13, 96, 25)),       # ceiling vent (48x12)
        ((0, 97, 48, 110), (48, 25, 96, 38)),      # ceiling duct (48x13)
        ((0, 206, 35, 261), (48, 38, 83, 93)),     # left fan (35x55)
        ((0, 262, 35, 316), (48, 93, 83, 147)),    # right fan (35x54)
        ((144, 189, 160, 201), (48, 147, 64, 159)),  # flame 1 (16x12)
        ((144, 202, 160, 214), (48, 159, 64, 171)),  # flame 2 (16x12)
        ((144, 215, 160, 227), (48, 171, 64, 183)),  # flame 3 (16x12)
    ], canvas_width=96)

    # Furniture sheet: table top base, shelf bracket, waste basket.
    compose(4001, [
        ((48, 23, 112, 45), (0, 0, 64, 22)),       # table base
        ((192, 71, 208, 100), (0, 22, 16, 43)),    # shelf bracket
        ((448, 270, 511, 341), (0, 43, 64, 104)),  # waste basket
    ])

    # Bonus sheet: clock, paper, battery, bands, grease (right-facing).
    # Native unscaled clock (32x29), battery (16x26), bands (32x23), and
    # grease (32x29 x 3) sit in the added column (x=88..120).
    compose(4002, [
        ((112, 0, 144, 29), (0, 42, 32, 70)),       # alarm clock (legacy slot)
        ((0, 125, 48, 146), (0, 127, 48, 148)),     # paper (unscaled 48x21)
        ((144, 55, 160, 81), (32, 0, 48, 25)),      # battery (legacy slot)
        ((112, 52, 144, 75), (20, 70, 48, 93)),     # rubber bands (legacy slot)
        ((112, 139, 144, 168), (0, 243, 32, 270)),  # grease standing
        ((112, 169, 144, 198), (0, 270, 32, 297)),  # grease falling 1
        ((112, 169, 144, 198), (0, 297, 32, 324)),  # grease falling 2
        ((112, 199, 144, 228), (32, 297, 64, 324)),  # grease fallen
        # Native unscaled column (x=88..120)
        ((112, 139, 144, 168), (88, 0, 120, 29)),    # grease standing (32x29)
        ((112, 169, 144, 198), (88, 29, 120, 58)),   # grease falling (32x29)
        ((112, 199, 144, 228), (88, 58, 120, 87)),   # grease fallen (32x29)
        ((112, 0, 144, 29), (88, 87, 120, 116)),     # alarm clock (32x29)
        ((144, 55, 160, 81), (88, 116, 104, 142)),   # battery (16x26)
        ((112, 52, 144, 75), (88, 142, 120, 165)),   # rubber bands (32x23)
    ], canvas_width=120)

    # Appliance sheet: native unscaled outlet (32x25 x 4), tea kettle (41x30),
    # Mac (45x58), shredder (64x24), and toaster (38x27) in x=80..144.
    compose(4005, [
        ((48, 46, 112, 70), (0, 0, 73, 22)),          # shredder (legacy slot)
        ((0, 147, 38, 174), (0, 22, 48, 49)),         # toaster (legacy slot)
        ((160, 264, 192, 289), (80, 22, 112, 47)),    # outlet (32x25)
        ((160, 290, 192, 315), (80, 47, 112, 72)),    # outlet spark 1
        ((160, 316, 192, 341), (80, 72, 112, 97)),    # outlet spark 2
        ((160, 290, 192, 315), (80, 97, 112, 122)),   # outlet spark 3
        ((0, 175, 41, 205), (80, 122, 121, 152)),     # tea kettle (41x30)
        ((256, 209, 301, 267), (80, 152, 125, 210)),  # Mac (45x58)
        ((48, 46, 112, 70), (80, 210, 144, 234)),     # shredder (64x24)
        ((0, 147, 38, 174), (80, 234, 118, 261)),     # toaster (38x27)
    ], canvas_width=144)

    # Rubber band projectile frames (G-Initialize.p bandRct[0..2], native 16x7).
    compose_fresh(4007, (16, 21), [
        ((192, 155, 208, 162), (0, 0, 16, 7)),
        ((192, 163, 208, 170), (0, 7, 16, 14)),
        ((192, 171, 208, 178), (0, 14, 16, 21)),
    ])

    # Transport sheet: the ceiling-transport slot carries the Glider 4
    # ceiling duct art (off ducts import as suction transports).
    compose(4008, [
        ((0, 97, 48, 110), (0, 16, 48, 29)),  # ceiling duct (unscaled 48x13)
    ])

    # Toast frames (native 32x31 x 6 = 32x186).
    compose_fresh(4009, (32, 186), [
        ((304, 84 + i * 32, 336, 115 + i * 32), (0, i * 31, 32, (i + 1) * 31))
        for i in range(6)
    ])

    # Native Glider 4 animated hazards (G-Initialize.p:1448-1480).
    # Balloons (4011/5011): 8 bobbing frames animateRct[2, 0..7] + popped [-1].
    balloon_boxes = [
        (112, 229, 144, 261), (112, 229, 144, 261),
        (112, 262, 144, 294), (112, 262, 144, 294),
        (112, 295, 144, 327), (112, 295, 144, 327),
        (112, 262, 144, 294), (112, 262, 144, 294),
        (304, 309, 336, 341),  # popped
    ]
    compose_fresh(4011, (32, 32 * len(balloon_boxes)), [
        (box, (0, i * 32, 32, (i + 1) * 32))
        for i, box in enumerate(balloon_boxes)
    ])

    # Copters (4012/5012): 8 spinning frames animateRct[1, 0..7] + crushed [-1].
    copter_boxes = [(160, i * 33, 192, i * 33 + 32) for i in range(8)] + [
        (304, 276, 336, 308),  # crushed
    ]
    compose_fresh(4012, (32, 32 * len(copter_boxes)), [
        (box, (0, i * 32, 32, (i + 1) * 32))
        for i, box in enumerate(copter_boxes)
    ])

    # Darts (4013/5013): flying animateRct[0, 0] + crushed animateRct[0, -1].
    compose_fresh(4013, (64, 44), [
        ((48, 0, 112, 22), (0, 0, 64, 22)),
        ((304, 0, 368, 22), (0, 22, 64, 44)),
    ])

    # Ball (two frames from the one Glider 4 basketball, native 32x32).
    compose(4014, [
        ((112, 76, 144, 108), (0, 0, 32, 32)),
        ((112, 76, 144, 108), (0, 32, 32, 64)),
    ])

    # Drip frames (native G4 srcRect[53..57]: 4 x 16x13 + falling 16x14 = 16x70).
    compose_fresh(4015, (16, 70), [
        ((192, 0, 208, 13), (0, 0, 16, 13)),
        ((192, 14, 208, 27), (0, 14, 16, 27)),
        ((192, 28, 208, 41), (0, 28, 16, 41)),
        ((192, 42, 208, 55), (0, 42, 16, 55)),
        ((192, 56, 208, 70), (0, 56, 16, 70)),
    ])

    # Fish bowl (native 32x29) and leaping fish frames (native 16x16).
    compose_fresh(4016, (32, 29), [((112, 109, 144, 138), (0, 0, 32, 29))])
    compose(4017, [((144, 109 + 17 * (i % 4), 160, 125 + 17 * (i % 4)), (0, i * 16, 16, (i + 1) * 16)) for i in range(8)])

    # Named picts: guitar (native 64x170 with real mask), books (native 64x55), painting, stairs.
    crop(sheet, 48, 127, 112, 297).save(os.path.join(prodir, "3991.png"))
    crop(masks, 48, 127, 112, 297).save(os.path.join(prodir, "3911.png"))

    crop(sheet, 48, 71, 112, 126).save(os.path.join(prodir, "3964.png"))
    crop(masks, 48, 71, 112, 126).save(os.path.join(prodir, "3922.png"))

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
    orphan_clock = os.path.join(prodir, "3101.png")
    if os.path.exists(orphan_clock):
        os.remove(orphan_clock)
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
