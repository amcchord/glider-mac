"""BinHex 4.0 decoder (Python's binhex module was removed in 3.11)."""

import struct


class BinHexError(Exception):
    pass


_ALPHABET = '!"#$%&\'()*+,-012345689@ABCDEFGHIJKLMNPQRSTUVXYZ[`abcdefhijklmpqr'
_DECODE = {c: i for i, c in enumerate(_ALPHABET)}


def _crc16_xmodem(data: bytes, crc: int = 0) -> int:
    for byte in data:
        crc ^= byte << 8
        for _ in range(8):
            if crc & 0x8000:
                crc = ((crc << 1) ^ 0x1021) & 0xFFFF
            else:
                crc = (crc << 1) & 0xFFFF
    return crc


def decode_binhex(path: str) -> tuple[str, bytes, bytes, bytes, bytes]:
    """Decode a .hqx/.binhex file.

    Returns (filename, type, creator, data_fork, resource_fork).
    """
    with open(path, "rb") as f:
        raw = f.read()

    marker = b"(This file must be converted with BinHex"
    start = raw.find(marker)
    if start == -1:
        start = 0
    colon = raw.find(b":", start)
    if colon == -1:
        raise BinHexError("no BinHex start marker ':' found")

    body_chars = []
    for byte in raw[colon + 1 :]:
        ch = chr(byte)
        if ch in ("\r", "\n", "\t", " "):
            continue
        if ch == ":":
            break
        body_chars.append(ch)
    else:
        raise BinHexError("no terminating ':' found")

    # 6-bit decode
    bits = 0
    bitcount = 0
    sixbit = bytearray()
    for ch in body_chars:
        if ch not in _DECODE:
            raise BinHexError(f"invalid BinHex character {ch!r}")
        bits = ((bits << 6) | _DECODE[ch]) & 0xFFFF
        bitcount += 6
        if bitcount >= 8:
            bitcount -= 8
            sixbit.append((bits >> bitcount) & 0xFF)

    # RLE expand (0x90 is the marker)
    out = bytearray()
    i = 0
    n = len(sixbit)
    while i < n:
        byte = sixbit[i]
        if byte == 0x90 and i + 1 < n:
            count = sixbit[i + 1]
            if count == 0:
                out.append(0x90)
            else:
                if not out:
                    raise BinHexError("RLE run with no previous byte")
                out += bytes([out[-1]]) * (count - 1)
            i += 2
        else:
            out.append(byte)
            i += 1

    # Header
    name_len = out[0]
    pos = 1
    filename = out[pos : pos + name_len].decode("macroman")
    pos += name_len
    pos += 1  # version
    ftype = bytes(out[pos : pos + 4]); pos += 4
    creator = bytes(out[pos : pos + 4]); pos += 4
    pos += 2  # flags
    data_len, rsrc_len = struct.unpack_from(">II", out, pos)
    pos += 8
    pos += 2  # header CRC

    data_fork = bytes(out[pos : pos + data_len])
    pos += data_len
    pos += 2  # data CRC
    rsrc_fork = bytes(out[pos : pos + rsrc_len])
    pos += rsrc_len

    return filename, ftype, creator, data_fork, rsrc_fork
