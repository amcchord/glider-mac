"""QuickDraw PICT decoder covering the subset used by Glider PRO artwork.

Handles version 1 and version 2 pictures containing bitmap/pixmap opcodes
(BitsRect, PackBitsRect, DirectBitsRect and their region variants). Vector
drawing opcodes are skipped where possible. Output is an RGBA PIL Image the
size of the picture frame.
"""

import struct
from dataclasses import dataclass

from PIL import Image

from .clut import mac_default_clut_8, mac_default_clut_4, mac_default_clut_2


class PictError(Exception):
    pass


@dataclass
class Rect:
    top: int
    left: int
    bottom: int
    right: int

    @property
    def width(self) -> int:
        return self.right - self.left

    @property
    def height(self) -> int:
        return self.bottom - self.top


class Reader:
    def __init__(self, data: bytes):
        self.data = data
        self.pos = 0

    def u8(self) -> int:
        v = self.data[self.pos]
        self.pos += 1
        return v

    def u16(self) -> int:
        v = struct.unpack_from(">H", self.data, self.pos)[0]
        self.pos += 2
        return v

    def s16(self) -> int:
        v = struct.unpack_from(">h", self.data, self.pos)[0]
        self.pos += 2
        return v

    def u32(self) -> int:
        v = struct.unpack_from(">I", self.data, self.pos)[0]
        self.pos += 4
        return v

    def take(self, n: int) -> bytes:
        v = self.data[self.pos : self.pos + n]
        if len(v) != n:
            raise PictError("unexpected end of picture data")
        self.pos += n
        return v

    def skip(self, n: int) -> None:
        self.pos += n

    def rect(self) -> Rect:
        return Rect(self.s16(), self.s16(), self.s16(), self.s16())

    def at_end(self) -> bool:
        return self.pos >= len(self.data)


def _unpackbits(reader: Reader, packed_len: int, expected: int) -> bytes:
    """PackBits decompression of one scanline."""
    out = bytearray()
    end = reader.pos + packed_len
    while reader.pos < end:
        flag = reader.u8()
        if flag == 0x80:
            continue
        if flag > 0x80:
            count = 257 - flag
            out += bytes([reader.u8()]) * count
        else:
            count = flag + 1
            out += reader.take(count)
    if len(out) < expected:
        out += bytes(expected - len(out))
    return bytes(out[:expected])


def _unpackbits16(reader: Reader, packed_len: int, expected_words: int) -> list[int]:
    """PackBits where the run unit is a 16-bit word (used by 16-bit DirectBits)."""
    out: list[int] = []
    end = reader.pos + packed_len
    while reader.pos < end:
        flag = reader.u8()
        if flag == 0x80:
            continue
        if flag > 0x80:
            count = 257 - flag
            word = struct.unpack(">H", reader.take(2))[0]
            out += [word] * count
        else:
            count = flag + 1
            for _ in range(count):
                out.append(struct.unpack(">H", reader.take(2))[0])
    if len(out) < expected_words:
        out += [0] * (expected_words - len(out))
    return out[:expected_words]


def _read_color_table(r: Reader) -> list[tuple[int, int, int]]:
    r.u32()  # ctSeed
    ct_flags = r.u16()
    ct_size = r.u16()  # count - 1
    device_table = bool(ct_flags & 0x8000)  # value field is meaningless; entries are sequential
    table = [(0, 0, 0)] * (ct_size + 1)
    for i in range(ct_size + 1):
        value = r.u16()
        red = r.u16() >> 8
        green = r.u16() >> 8
        blue = r.u16() >> 8
        if device_table:
            idx = i
        elif value <= ct_size:
            idx = value
        else:
            idx = 0
        table[idx] = (red, green, blue)
    return table


def _skip_region(r: Reader) -> None:
    size = r.u16()
    r.skip(size - 2)


def _read_pixmap(r: Reader, has_base_addr: bool) -> dict:
    if has_base_addr:
        r.u32()  # baseAddr
    row_bytes_raw = r.u16()
    is_pixmap = bool(row_bytes_raw & 0x8000)
    row_bytes = row_bytes_raw & 0x3FFF
    bounds = r.rect()
    pm = {
        "is_pixmap": is_pixmap,
        "row_bytes": row_bytes,
        "bounds": bounds,
        "pixel_size": 1,
        "cmp_count": 1,
        "pack_type": 0,
    }
    if is_pixmap:
        r.u16()  # pmVersion
        pm["pack_type"] = r.u16()
        r.u32()  # packSize
        r.u32()  # hRes
        r.u32()  # vRes
        pm["pixel_type"] = r.u16()
        pm["pixel_size"] = r.u16()
        pm["cmp_count"] = r.u16()
        r.u16()  # cmpSize
        r.u32()  # planeBytes
        r.u32()  # pmTable
        r.u32()  # pmReserved
    return pm


def _default_clut(depth: int) -> list[tuple[int, int, int]]:
    if depth == 8:
        return mac_default_clut_8()
    if depth == 4:
        return mac_default_clut_4()
    if depth == 2:
        return mac_default_clut_2()
    return [(255, 255, 255), (0, 0, 0)]


def _expand_indexed(row: bytes, depth: int, width: int) -> list[int]:
    out: list[int] = []
    if depth == 8:
        return list(row[:width])
    if depth == 4:
        for byte in row:
            out.append(byte >> 4)
            out.append(byte & 0x0F)
    elif depth == 2:
        for byte in row:
            out += [(byte >> 6) & 3, (byte >> 4) & 3, (byte >> 2) & 3, byte & 3]
    elif depth == 1:
        for byte in row:
            for bit in range(7, -1, -1):
                out.append((byte >> bit) & 1)
    else:
        raise PictError(f"unsupported indexed depth {depth}")
    return out[:width]


def _blit_indexed(
    canvas: Image.Image,
    frame: Rect,
    pm: dict,
    clut: list[tuple[int, int, int]],
    rows: list[bytes],
    dst: Rect,
    mode: int,
) -> None:
    bounds = pm["bounds"]
    depth = pm["pixel_size"]
    width = bounds.width
    height = bounds.height
    img = Image.new("RGBA", (width, height))
    px = img.load()
    transparent = mode & 0x3F == 36 or mode & 0x3F == 1  # transparent / srcOr
    for y in range(height):
        indices = _expand_indexed(rows[y], depth, width)
        for x in range(width):
            idx = indices[x] if indices[x] < len(clut) else 0
            rgb = clut[idx]
            if transparent and rgb == (255, 255, 255) and mode & 0x3F == 36:
                px[x, y] = (0, 0, 0, 0)
            else:
                px[x, y] = (rgb[0], rgb[1], rgb[2], 255)
    if dst.width != width or dst.height != height:
        img = img.resize((max(dst.width, 1), max(dst.height, 1)), Image.NEAREST)
    canvas.alpha_composite(img, (dst.left - frame.left, dst.top - frame.top))


def _blit_direct(
    canvas: Image.Image,
    frame: Rect,
    pixels: list[list[tuple[int, int, int]]],
    src_bounds: Rect,
    dst: Rect,
) -> None:
    height = len(pixels)
    width = len(pixels[0]) if height else 0
    img = Image.new("RGBA", (width, height))
    px = img.load()
    for y in range(height):
        for x in range(width):
            rgb = pixels[y][x]
            px[x, y] = (rgb[0], rgb[1], rgb[2], 255)
    if dst.width != width or dst.height != height:
        img = img.resize((max(dst.width, 1), max(dst.height, 1)), Image.NEAREST)
    canvas.alpha_composite(img, (dst.left - frame.left, dst.top - frame.top))


def _read_bits_op(r: Reader, canvas: Image.Image, frame: Rect, packed: bool, has_region: bool, direct: bool) -> None:
    pm = _read_pixmap(r, has_base_addr=direct)
    clut: list[tuple[int, int, int]] = []
    if pm["is_pixmap"] and not direct:
        clut = _read_color_table(r)
    src = r.rect()
    dst = r.rect()
    mode = r.u16()
    if has_region:
        _skip_region(r)

    bounds = pm["bounds"]
    row_bytes = pm["row_bytes"]
    height = bounds.height

    if direct:
        pack_type = pm["pack_type"]
        pixel_size = pm["pixel_size"]
        pixels: list[list[tuple[int, int, int]]] = []
        for _ in range(height):
            if pixel_size == 32:
                if pack_type == 1 or row_bytes < 8:
                    raw = r.take(row_bytes)
                    comps = raw
                elif pack_type == 4:
                    if row_bytes > 250:
                        packed_len = r.u16()
                    else:
                        packed_len = r.u8()
                    cmp_count = pm["cmp_count"]
                    comps = _unpackbits(r, packed_len, cmp_count * bounds.width)
                else:
                    raise PictError(f"unsupported 32-bit packType {pack_type}")
                row_px = []
                w = bounds.width
                cmp_count = pm["cmp_count"]
                if pack_type == 1 or row_bytes < 8:
                    for x in range(w):
                        off = x * 4
                        row_px.append((comps[off + 1], comps[off + 2], comps[off + 3]))
                else:
                    if cmp_count == 3:
                        for x in range(w):
                            row_px.append((comps[x], comps[w + x], comps[2 * w + x]))
                    else:
                        for x in range(w):
                            row_px.append((comps[w + x], comps[2 * w + x], comps[3 * w + x]))
                pixels.append(row_px)
            elif pixel_size == 16:
                if pack_type == 3:
                    if row_bytes > 250:
                        packed_len = r.u16()
                    else:
                        packed_len = r.u8()
                    words = _unpackbits16(r, packed_len, bounds.width)
                else:
                    raw = r.take(row_bytes)
                    words = list(struct.unpack(f">{row_bytes // 2}H", raw))[: bounds.width]
                row_px = []
                for word in words:
                    red = ((word >> 10) & 0x1F) << 3
                    green = ((word >> 5) & 0x1F) << 3
                    blue = (word & 0x1F) << 3
                    row_px.append((red | red >> 5, green | green >> 5, blue | blue >> 5))
                pixels.append(row_px)
            else:
                raise PictError(f"unsupported direct pixel size {pixel_size}")
        _blit_direct(canvas, frame, pixels, bounds, dst)
        return

    # Indexed (or 1-bit bitmap) path
    if not pm["is_pixmap"]:
        clut = [(255, 255, 255), (0, 0, 0)]
    depth = pm["pixel_size"] if pm["is_pixmap"] else 1
    rows: list[bytes] = []
    for _ in range(height):
        if not packed or row_bytes < 8:
            rows.append(r.take(row_bytes))
        else:
            if row_bytes > 250:
                packed_len = r.u16()
            else:
                packed_len = r.u8()
            rows.append(_unpackbits(r, packed_len, row_bytes))
    _blit_indexed(canvas, frame, pm, clut, rows, dst, mode)


# Opcode data sizes for v2 opcodes we skip. None means "handled specially".
_V2_SKIP_SIZES = {
    0x0000: 0,
    0x001A: 6, 0x001B: 6, 0x001C: 0, 0x001D: 6, 0x001E: 0, 0x001F: 6,
    0x0003: 2, 0x0004: 1, 0x0005: 2, 0x0008: 2, 0x000D: 2,
    0x0006: 4, 0x0007: 4, 0x000B: 4, 0x000C: 4, 0x000E: 4, 0x000F: 4,
    0x0021: 4, 0x0011: 1,
    0x0002: 8, 0x0009: 8, 0x000A: 8, 0x0010: 8, 0x0020: 8,
    0x002D: 10, 0x002E: 10,
    0x0022: 6,
    0x0030: 8, 0x0031: 8, 0x0032: 8, 0x0033: 8, 0x0034: 8,
    0x0038: 0, 0x0039: 0, 0x003A: 0, 0x003B: 0, 0x003C: 0,
    0x0040: 8, 0x0041: 8, 0x0042: 8, 0x0043: 8, 0x0044: 8,
    0x0048: 0, 0x0049: 0, 0x004A: 0, 0x004B: 0, 0x004C: 0,
    0x0050: 8, 0x0051: 8, 0x0052: 8, 0x0053: 8, 0x0054: 8,
    0x0058: 0, 0x0059: 0, 0x005A: 0, 0x005B: 0, 0x005C: 0,
    0x0060: 12, 0x0061: 12, 0x0062: 12, 0x0063: 12, 0x0064: 12,
    0x0068: 4, 0x0069: 4, 0x006A: 4, 0x006B: 4, 0x006C: 4,
    0x00A0: 2,
}


def decode_pict(data: bytes, is_resource: bool = True) -> Image.Image:
    r = Reader(data)
    r.u16()  # picSize (low word, unreliable)
    frame = r.rect()
    canvas: Image.Image | None = None

    # Detect version
    b = r.u8()
    version = 0
    if b == 0x11:
        version = r.u8()  # 0x01
        if version != 0x01:
            raise PictError(f"bad version byte {version}")
        version = 1
    elif b == 0x00:
        op = r.u8()
        if op != 0x11:
            raise PictError("missing version opcode")
        v = r.u16()
        if v != 0x02FF:
            raise PictError(f"bad v2 version {v:#x}")
        version = 2
    else:
        raise PictError(f"unexpected first opcode byte {b:#x}")

    canvas = Image.new("RGBA", (max(frame.width, 1), max(frame.height, 1)), (255, 255, 255, 255))

    if version == 1:
        _decode_v1(r, canvas, frame)
    else:
        _decode_v2(r, canvas, frame)
    return canvas


def _decode_v1(r: Reader, canvas: Image.Image, frame: Rect) -> None:
    while not r.at_end():
        op = r.u8()
        if op == 0xFF:
            return
        elif op == 0x00:
            continue
        elif op == 0x01:
            _skip_region(r)
        elif op in (0x02,):
            r.skip(8)
        elif op in (0x03, 0x04, 0x05, 0x08, 0x0D):
            r.skip(2)
        elif op in (0x06, 0x07, 0x0B, 0x0C, 0x0E, 0x0F):
            r.skip(4)
        elif op in (0x09, 0x0A, 0x10):
            r.skip(8)
        elif op == 0x11:
            r.skip(1)
        elif op == 0xA0:
            r.skip(2)
        elif op == 0xA1:
            r.u16()
            size = r.u16()
            r.skip(size)
        elif 0x20 <= op <= 0x22:
            r.skip({0x20: 8, 0x21: 4, 0x22: 6}[op])
        elif op == 0x23:
            r.skip(2)
        elif 0x28 <= op <= 0x2A:
            # text ops: LongText / DHText / DVText
            if op == 0x28:
                r.skip(4)
            else:
                r.skip(1)
            n = r.u8()
            r.skip(n)
        elif op == 0x2B:
            r.skip(2)
            n = r.u8()
            r.skip(n)
        elif 0x30 <= op <= 0x34 or 0x40 <= op <= 0x44 or 0x50 <= op <= 0x54:
            r.skip(8)
        elif 0x38 <= op <= 0x3C or 0x48 <= op <= 0x4C or 0x58 <= op <= 0x5C:
            pass
        elif 0x60 <= op <= 0x64:
            r.skip(12)
        elif 0x68 <= op <= 0x6C:
            r.skip(4)
        elif 0x70 <= op <= 0x74 or 0x78 <= op <= 0x7C:
            _skip_region(r)  # polygons: first word is size
        elif 0x80 <= op <= 0x84 or 0x88 <= op <= 0x8C:
            _skip_region(r)
        elif op == 0x90:
            _read_bits_op(r, canvas, frame, packed=False, has_region=False, direct=False)
        elif op == 0x91:
            _read_bits_op(r, canvas, frame, packed=False, has_region=True, direct=False)
        elif op == 0x98:
            _read_bits_op(r, canvas, frame, packed=True, has_region=False, direct=False)
        elif op == 0x99:
            _read_bits_op(r, canvas, frame, packed=True, has_region=True, direct=False)
        else:
            raise PictError(f"unhandled v1 opcode {op:#x} at {r.pos}")


def _decode_v2(r: Reader, canvas: Image.Image, frame: Rect) -> None:
    while not r.at_end():
        if r.pos % 2 == 1:
            r.skip(1)
        op = r.u16()
        if op == 0x00FF:
            return
        if op == 0x0C00:  # HeaderOp
            r.skip(24)
        elif op == 0x0001:  # Clip
            _skip_region(r)
        elif op in (0x0070, 0x0071, 0x0072, 0x0073, 0x0074, 0x0080, 0x0081, 0x0082, 0x0083, 0x0084):
            size = r.u16()
            r.skip(size - 2)
        elif op == 0x0090:
            _read_bits_op(r, canvas, frame, packed=False, has_region=False, direct=False)
        elif op == 0x0091:
            _read_bits_op(r, canvas, frame, packed=False, has_region=True, direct=False)
        elif op == 0x0098:
            _read_bits_op(r, canvas, frame, packed=True, has_region=False, direct=False)
        elif op == 0x0099:
            _read_bits_op(r, canvas, frame, packed=True, has_region=True, direct=False)
        elif op == 0x009A:
            _read_bits_op(r, canvas, frame, packed=True, has_region=False, direct=True)
        elif op == 0x009B:
            _read_bits_op(r, canvas, frame, packed=True, has_region=True, direct=True)
        elif op == 0x00A1:  # LongComment
            r.u16()
            size = r.u16()
            r.skip(size)
        elif 0x0028 <= op <= 0x002B:
            if op == 0x0028:
                r.skip(4)
            elif op in (0x0029, 0x002A):
                r.skip(1)
            else:
                r.skip(2)
            n = r.u8()
            r.skip(n)
        elif op in _V2_SKIP_SIZES:
            r.skip(_V2_SKIP_SIZES[op])
        elif 0x0100 <= op <= 0x7FFF:
            r.skip((op >> 8) * 2)
        else:
            raise PictError(f"unhandled v2 opcode {op:#06x} at {r.pos}")
