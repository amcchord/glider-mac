# Glider 1.5 acceptance evidence

Captured in Apple's iPhone Duo simulator with Xcode 27.2 and the Duo variant of iOS 27.2 (24B91016s). Closed, open, book and laptop positions were changed in Device Hub during the same flight. The fold moves between the two banks of controls without resetting the room or the score. These are simulator captures, not photographs of a physical phone.

| Capture | What it checks |
| --- | --- |
| [Open](duo-open.png) | Ordinary Glider 4 flight with the original player sprite on the flat inner display. |
| [Book](duo-book.png) | Ordinary flight in book position. The room occupies the left pane, the instruments the right. |
| [Laptop](duo-laptop-counter-stress.png) | Room and instruments above the fold, touch controls below. The long title and nine-digit score are deliberate test data. |
| [Cover](duo-cover-counter-stress.png) | The score and Pause control on the narrow cover display. |
| [Keyboard](duo-remap.png) | A real Mac keyboard event forwarded through Device Hub assigned J to Move Left. |
| [Keyboard after relaunch](duo-keyboard-persistence.png) and [pause](duo-keyboard-pause.png) | J and K persisted. K resumed and paused flight; held movement, energize and fire keys left the results screen unchanged. Defaults were restored. |
| [Glider 4 sprite](glider4-player.png) | The player inside *The House*, compared pixel-for-pixel against original PICT 128 and mask 129 in the rendering test. |
| [iPhone 17 Pro](iphone17pro-status.png) and [iPad Pro 11-inch](ipad11-status-portrait.png) | Nine-digit score, energy, bands and pause remain visible across screen sizes and orientation. |
| [iPhone house map](iphone17pro-map.png) | Monty Hall was selected by name and number. It is room 40 in the 63-room linked house. |

XCTest's `typeKey` did not deliver a key to the Duo simulator on iOS 27.1 or 27.2, including when a native text field had focus. The release workflow runs the Duo display and touch tests there and executes the hardware-key automation on iPad. Use Device Hub's Capture Keyboard option for the Duo hardware-key check. Real-device thumb comfort and hinge ergonomics remain TestFlight checks.

The release revision was `d82016b`. Local runs had no failed or skipped tests: 135 macOS-hosted, 11 iPhone 17 Pro (iOS 26.5), 11 iPad Pro 11-inch (iOS 27.2), and 9 each on the iOS 27.1 and 27.2 Duo simulators. App Store screenshot collection is an opt-in tool, not an acceptance test. The 12 playable Glider 4 entries exercised 643 authored transports and 1,236 open-wall crossings, including all 13 valid finishes. All 22 PRO house files round-tripped byte-for-byte.
