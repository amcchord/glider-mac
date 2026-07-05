"""Parser for Rez text files containing `data 'TYPE' (ID, ...) { $"..." };` blocks."""

import re
from dataclasses import dataclass, field


@dataclass
class RezResource:
    type: str
    id: int
    name: str
    data: bytes


_BLOCK_RE = re.compile(r"data '(.{4})' \((-?\d+)(?:,\s*\"((?:[^\"\\]|\\.)*)\")?")
_HEX_RE = re.compile(r'\$"([0-9A-Fa-f \t]*)"')


def _unescape_name(name: str) -> str:
    # Rez string escapes: \0xNN, \", \\, \n, \t
    out = []
    i = 0
    while i < len(name):
        c = name[i]
        if c == "\\" and i + 1 < len(name):
            nxt = name[i + 1]
            if nxt == "0" and name[i + 2 : i + 3] == "x":
                out.append(chr(int(name[i + 3 : i + 5], 16)))
                i += 5
                continue
            mapping = {"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}
            out.append(mapping.get(nxt, nxt))
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def parse_rez_text(path: str) -> list[RezResource]:
    resources: list[RezResource] = []
    current: RezResource | None = None
    chunks: list[bytes] = []
    with open(path, "r", encoding="macroman") as f:
        for line in f:
            if current is None:
                if line.startswith("data '"):
                    m = _BLOCK_RE.match(line)
                    if not m:
                        raise ValueError(f"Unparseable data block header: {line!r}")
                    name = _unescape_name(m.group(3)) if m.group(3) else ""
                    current = RezResource(m.group(1), int(m.group(2)), name, b"")
                    chunks = []
            else:
                stripped = line.strip()
                if stripped.startswith("};"):
                    current.data = b"".join(chunks)
                    resources.append(current)
                    current = None
                else:
                    m = _HEX_RE.search(line)
                    if m:
                        hexstr = m.group(1).replace(" ", "").replace("\t", "")
                        chunks.append(bytes.fromhex(hexstr))
    if current is not None:
        raise ValueError("Unterminated data block at end of file")
    return resources
