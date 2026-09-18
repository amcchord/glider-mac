# iPad scaling and keyboard evidence — 2026-09-18

PNG files are original simulator screenshots (orientation metadata may rotate
landscape images). `pixel-room` and `keyboard-fullscreen` use a DEBUG fixture
with a long room name, 999 bands/energy, 99 gliders, and score 123,456,789.
Those values deliberately stress header layout; they are not gameplay changes.

- `ipad-11-pixel-room-landscape.png`: 2420×1668 display; 2048×1288 room at 4×.
- `ipad-mini-pixel-room-landscape.png`: 2266×1488; 2048×1288 room at 4×.
- `ipad-mini-pixel-room-portrait.png`: 1488×2266; 1024×644 room at 2×.
- `ipad-13-pixel-room-landscape.png`: 2752×2064; 2560×1610 room at 5×.
- `keyboard-fullscreen` pairs demonstrate hidden pads and the reclaimed canvas.
- `keyboard-custom-mappings` / `keyboard-default-mappings` document the editor.

For those four images, physical room origins after EXIF orientation are
(186,246), (109,156), (232,539), and (96,283). Every one of the 512×322 original pixel
blocks is uniform at its expected integer scale (164,864/164,864).

Xcode result bundles are under `DerivedData/iPadPolish/`; the full 91-test
engine/shared acceptance is `DerivedData/iPadMac/FinalAcceptance.xcresult`.
See the project journal for test reruns and physical-device limits.
