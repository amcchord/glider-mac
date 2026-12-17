# Glider 1.7 verification

Captured at `3fdf602` with Xcode 27.3 on the iPhone Duo simulator, iOS 27.2
(24B91016s). The screenshots show the app's debug status preview using
The House, with a long title and large counter values. They are not
photographs of a physical device. Device Hub controls the hinge; only the
active display is captured. The app reads the window's reported divisions.

| Capture | What to check |
| --- | --- |
| [Cover, portrait](duo-cover.png) | Two rows leave space for all four counters. |
| [Book](duo-book.png) | Full room on one side, score and Pause on the other. Touch targets stay at the outer edges. |
| [Book, paused](duo-book-pause.png) | The entire menu fits on one side of the hinge. |
| [Laptop](duo-laptop.png) | Full room above the hinge; score, Pause and both pads below. |
| [Laptop, keyboard detected](duo-laptop-keys.png) | The keyboard-presence fixture hides only the touch pads. |
| [Fully open](duo-open.png) | The room returns to its original aspect ratio. |
| [Folded back to cover, landscape](duo-return.png) | Only the title shortens. Score and inventory stay visible. |

The return to landscape exposed a second issue in the pause menu: only
the top of the first settings row was visible. The repeated test at
`c501dc7` verifies all four settings are on screen and hittable in
[landscape Pause](duo-cover-pause.png).

At `6497e06`, the house list aligns with the search field on the
[Duo cover](duo-picker.png), [iPhone 17 Pro](iphone-picker.png) and
[11-inch iPad](ipad-picker.png). The sidebar no longer meets the artwork
without a margin. On the Duo 27.2 simulator, a Mac key sent through Device
Hub changed Move Left to [J after relaunch](duo-key-persist.png). After
resetting the bindings and relaunching, [Left and A were restored](duo-kb-check.png).

The Mac-hosted render tests also capture [the time bonus in the departing room](glider4-timebonus.png),
[airflow after turning on a thermostat](glider4-thermostat-air.png),
[a dark room](glider4-darkroom.png) and [its vents after the light turns on](glider4-lit-air.png),
and [a glider resting on grease](glider4-grease.png).
See the [quality checklist](../../docs/progress/QUALITY-1.7.md) for acceptance results.

## Watch and TV follow-up

The 27.3 simulators show [The House on Watch SE 3, 40 mm](watch-40-house.png),
[Slumberland on Series 12, 46 mm](watch-46-slumberland.png), and
[The House on Apple TV 4K at 1080p](tv-house.png). The Watch and TV
apps are separate from iOS TestFlight 1.7.
