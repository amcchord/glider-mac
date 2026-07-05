"""Decoder for classic Mac 'snd ' resources -> WAV.

Handles format 1 and format 2 resources containing a sampled sound
(standard, extended, or compressed header; only uncompressed data supported).
"""

import math
import struct
import subprocess
import tempfile
import os
import wave


class SndError(Exception):
    pass


class CompressedSnd(SndError):
    def __init__(self, payload: bytes, sample_rate: float, channels: int, compression_id: int):
        super().__init__(f"compressed snd (compressionID {compression_id})")
        self.payload = payload
        self.sample_rate = sample_rate
        self.channels = channels
        self.compression_id = compression_id


def decode_snd(data: bytes) -> tuple[bytes, int, int, int]:
    """Return (pcm_bytes, sample_rate, channels, sample_width_bytes)."""
    fmt = struct.unpack_from(">h", data, 0)[0]
    offset = 2
    if fmt == 1:
        num_data_formats = struct.unpack_from(">h", data, offset)[0]
        offset += 2 + num_data_formats * 6
    elif fmt == 2:
        offset += 2  # reference count
    else:
        raise SndError(f"unknown snd format {fmt}")

    num_commands = struct.unpack_from(">h", data, offset)[0]
    offset += 2
    sound_data_offset = None
    for _ in range(num_commands):
        cmd, param1, param2 = struct.unpack_from(">Hhi", data, offset)
        offset += 8
        cmd &= 0x7FFF
        if cmd in (80, 81):  # soundCmd, bufferCmd
            sound_data_offset = param2
    if sound_data_offset is None:
        raise SndError("no bufferCmd/soundCmd found")

    ptr = sound_data_offset
    (data_pointer, length, sample_rate_fixed, loop_start, loop_end, encode, base_freq) = struct.unpack_from(
        ">IIIIIBB", data, ptr
    )
    ptr += 22
    sample_rate = sample_rate_fixed / 65536.0

    if encode == 0x00:  # standard header: 8-bit mono
        pcm = data[ptr : ptr + length]
        return bytes(pcm), int(round(sample_rate)), 1, 1
    if encode == 0xFF:  # extended header
        num_channels = length
        num_frames, = struct.unpack_from(">I", data, ptr)
        ptr += 4
        ptr += 10  # AIFFSampleRate (extended80)
        ptr += 4 + 4 + 4  # markerChunk, instrumentChunks, AESRecording
        sample_size, = struct.unpack_from(">H", data, ptr)
        ptr += 2
        ptr += 2 + 4 + 4 + 4  # futureUse1..4
        width = max(1, sample_size // 8)
        total = num_frames * num_channels * width
        pcm = data[ptr : ptr + total]
        return bytes(pcm), int(round(sample_rate)), num_channels, width
    if encode == 0xFE:  # compressed header
        num_channels = length
        num_frames, = struct.unpack_from(">I", data, ptr)
        ptr += 4
        ptr += 10  # AIFFSampleRate
        ptr += 4  # markerChunk
        ptr += 4  # format (OSType)
        ptr += 4 + 4 + 4  # futureUse2, stateVars, leftOverSamples
        compression_id, packet_size, snth_id, sample_size = struct.unpack_from(">hhhh", data, ptr)
        ptr += 8
        payload = data[ptr:]
        raise CompressedSnd(payload, sample_rate, num_channels, compression_id)
    raise SndError(f"unknown snd encode {encode:#x}")


def _extended80(value: float) -> bytes:
    """Encode a float as an 80-bit IEEE 754 extended (AIFF sample rate)."""
    if value == 0:
        return b"\x00" * 10
    sign = 0
    if value < 0:
        sign = 0x8000
        value = -value
    mantissa, exponent = math.frexp(value)
    exponent += 16382
    mant = int(mantissa * (1 << 64))
    return struct.pack(">HQ", sign | exponent, mant)


def _mace_to_pcm(payload: bytes, rate: float, channels: int, compression_id: int) -> bytes:
    """Decode MACE 3:1 / 6:1 audio by wrapping it in AIFF-C and running ffmpeg."""
    if compression_id == 3:
        ctype, cname, ratio = b"MAC3", b"MACE 3-to-1", 3
    elif compression_id == 4:
        ctype, cname, ratio = b"MAC6", b"MACE 6-to-1", 6
    else:
        raise SndError(f"unsupported compressionID {compression_id}")

    num_sample_frames = (len(payload) // channels) * ratio
    name_chunk = bytes([len(cname)]) + cname
    if len(name_chunk) % 2:
        name_chunk += b"\x00"
    comm_body = (
        struct.pack(">hIh", channels, num_sample_frames, 8)
        + _extended80(rate)
        + ctype
        + name_chunk
    )
    comm = b"COMM" + struct.pack(">I", len(comm_body)) + comm_body
    if len(comm) % 2:
        comm += b"\x00"
    ssnd_body = struct.pack(">II", 0, 0) + payload
    ssnd = b"SSND" + struct.pack(">I", len(ssnd_body)) + ssnd_body
    if len(ssnd) % 2:
        ssnd += b"\x00"
    fver = b"FVER" + struct.pack(">I", 4) + struct.pack(">I", 0xA2805140)
    form_body = b"AIFC" + fver + comm + ssnd
    aifc = b"FORM" + struct.pack(">I", len(form_body)) + form_body

    with tempfile.TemporaryDirectory() as tmp:
        src = os.path.join(tmp, "in.aifc")
        dst = os.path.join(tmp, "out.wav")
        with open(src, "wb") as f:
            f.write(aifc)
        result = subprocess.run(
            ["ffmpeg", "-y", "-v", "error", "-i", src, "-acodec", "pcm_u8", dst],
            capture_output=True,
        )
        if result.returncode != 0:
            raise SndError(f"ffmpeg failed: {result.stderr.decode()[:200]}")
        with wave.open(dst, "rb") as w:
            return w.readframes(w.getnframes())


def snd_to_wav(data: bytes, out_path: str) -> None:
    try:
        pcm, rate, channels, width = decode_snd(data)
    except CompressedSnd as comp:
        pcm = _mace_to_pcm(comp.payload, comp.sample_rate, comp.channels, comp.compression_id)
        rate = int(round(comp.sample_rate))
        channels = comp.channels
        width = 1
    with wave.open(out_path, "wb") as w:
        w.setnchannels(channels)
        w.setsampwidth(width)
        w.setframerate(rate)
        w.writeframes(pcm)
