"""Standard classic Mac OS color lookup tables."""


def mac_default_clut_8() -> list[tuple[int, int, int]]:
    """The standard Mac OS 8-bit (256 color) palette."""
    levels = (0xFF, 0xCC, 0x99, 0x66, 0x33, 0x00)
    cube = []
    for red in levels:
        for green in levels:
            for blue in levels:
                cube.append((red, green, blue))
    # Cube is 216 entries; the final black entry is dropped and replaced by ramps.
    palette = cube[:215]
    ramp_levels = (0xEE, 0xDD, 0xBB, 0xAA, 0x88, 0x77, 0x55, 0x44, 0x22, 0x11)
    for level in ramp_levels:
        palette.append((level, 0, 0))
    for level in ramp_levels:
        palette.append((0, level, 0))
    for level in ramp_levels:
        palette.append((0, 0, level))
    for level in ramp_levels:
        palette.append((level, level, level))
    palette.append((0, 0, 0))
    assert len(palette) == 256
    return palette


def mac_default_clut_4() -> list[tuple[int, int, int]]:
    """The standard Mac OS 4-bit (16 color) palette."""
    return [
        (0xFF, 0xFF, 0xFF),
        (0xFC, 0xF3, 0x05),
        (0xFF, 0x64, 0x02),
        (0xDD, 0x08, 0x06),
        (0xF2, 0x08, 0x84),
        (0x46, 0x00, 0xA5),
        (0x00, 0x00, 0xD4),
        (0x02, 0xAB, 0xEA),
        (0x1F, 0xB7, 0x14),
        (0x00, 0x64, 0x11),
        (0x56, 0x2C, 0x05),
        (0x90, 0x71, 0x3A),
        (0xC0, 0xC0, 0xC0),
        (0x80, 0x80, 0x80),
        (0x40, 0x40, 0x40),
        (0x00, 0x00, 0x00),
    ]


def mac_default_clut_2() -> list[tuple[int, int, int]]:
    return [
        (0xFF, 0xFF, 0xFF),
        (0xAC, 0xAC, 0xAC),
        (0x55, 0x55, 0x55),
        (0x00, 0x00, 0x00),
    ]
