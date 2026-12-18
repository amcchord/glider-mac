[Handbook](../README.md) · [Build and test](build.md) · [Player’s house guide](../guide/houses.md)

# How the port works

A house file describes rooms. The runtime turns those rooms into a world with working lights, air, links and collisions. A platform shell supplies input and displays frames. To change where a button sits, start in the shell. To change how the glider flies, start in the engine and compare with the original game.

## Follow one frame

1. Native apps send touch, keyboard and controller state to [GameSession](../../GliderApp/Sources/Shared/GameSession.swift). The browser combines held keys, pointers and the gamepad in [play.js](../../Web/src/play.js). Both run the simulation in fixed 1/30-second steps.
2. [GamePlay.stepFrame](../../GliderApp/Sources/Engine/GamePlay.swift) coordinates motion, object interactions, animation and room transitions. Order matters. In Glider 4 a pickup can supply a battery unit for that same frame’s boost. Moving the pickup check later changes the flight.
3. [GamePlayGlider](../../GliderApp/Sources/Engine/GamePlayGlider.swift) applies input and movement. Glider 4 uses direct speed and flat gravity; PRO uses inertia. [GamePlayGlider4](../../GliderApp/Sources/Engine/GamePlayGlider4.swift) keeps the older game’s enemies and object geometry distinct.
4. [GamePlayRender](../../GliderApp/Sources/Engine/GamePlayRender.swift) keeps a background map, composites moving sprites into a work map, then presents the result. Background rectangles restore the areas behind the sprites for the next frame. A room measures 512 × 322. The Mac score strip adds 20 rows; other shells can present the room and their own instruments separately.

Coordinates follow QuickDraw: the origin is top left, and positive vertical values move down. A Glider 4 vent’s `amount` can be an absolute end coordinate, not the length of its air column. Before changing a collision box, check the imported rectangle as well as the visible sprite.

## Houses on disk

**Glider PRO.** [HouseFile](../../GliderApp/Sources/Engine/HouseFile.swift) reads big-endian values and Pascal strings. Each 348-byte room includes 24 object slots of 12 bytes each. The object type determines how the other bytes are interpreted. Empty slots, unused fields and trailing bytes can contain data. Preserve them even when the editor doesn’t display them. The round-trip test compares the entire file.

Floors and suites locate rooms. A link identifies a destination room and object slot. Use [HouseRuntime](../../GliderApp/Sources/Engine/HouseRuntime.swift) to pack and unpack room coordinates; the ordering depends on file version. A display number isn’t necessarily a room index: PRO files can have empty rooms.

**Glider 4.** Each 13,830-byte file has space for 40 rooms. [Glider4Importer](../../GliderApp/Sources/Engine/Glider4Importer.swift) converts all parts to a single row of PRO rooms. A sidecar preserves original rectangles and enemy metadata. Synthetic lights and transports support classic behavior in the runtime. They don’t belong in the original authoring records.

### Example: Monty Hall

In The House, Monty Hall is room 40. Its third intake targets 41. To distinguish the next room from the end of the house:

1. Follow the header’s next-file name before resolving any exits. On the web, [chains](../../Web/src/files.js) rejects missing, overlapping and circular parts.
2. Assign each part a base. The two parts here contain 40 and 23 rooms, so their zero-based starts are 0 and 40.
3. For a duct, subtract the current part’s actual room count. For stairs, subtract **40**, even if the part is short. Target 41 in this duct means room 1 of part two, global index 40.
4. If the destination doesn’t resolve, the converted transport uses the house-exit marker. An open right wall is a finish only in the last room of the last part.

The regression is `testMontyHallThirdIntakeContinuesIntoPartTwo` in [Glider4ImportTests](../../GliderApp/Tests/Glider4ImportTests.swift). [ClassicBuilder](../../Web/Bridge/ClassicBuilder.swift) writes new chains and [check.mjs](../../Web/check.mjs) exports, reimports and flies across the boundary.

## Where platform code lives

| Area | Entry points |
| --- | --- |
| Mac windows, commands, keyboard | [App](../../GliderApp/Sources/App) |
| Touch, safe areas and folds | [iOS](../../GliderApp/Sources/iOS), [TouchZones](../../GliderApp/Sources/Shared/TouchZones.swift) |
| House explorer and dialogs | [SharedUI](../../GliderApp/Sources/SharedUI) |
| Watch and TV | [Console](../../GliderApp/Sources/Console) |
| House editing | [EditorModel](../../GliderApp/Sources/Editor/EditorModel.swift), [browser editor](../../Web/src/editor.js) |
| Audio, saves and asset lookup | [Shared](../../GliderApp/Sources/Shared) |

[Web/build.sh](../../Web/build.sh) compiles the engine, editor model and bridge for WASI. Browser implementations replace the native pixel map and sprite store. [Browser.swift](../../Web/Bridge/Browser.swift) handles commands such as open, play and save. [runtime.js](../../Web/src/runtime.js) puts the command bytes into module memory; frame steps pass input bits directly. [canvas.js](../../Web/src/canvas.js) draws to Canvas 2D and [audio.js](../../Web/src/audio.js) handles Web Audio.

The browser keeps files, their index and checkpoints in [IndexedDB](../../Web/src/storage.js). Saving an edited house updates its file and index together and removes obsolete progress. The optional [leaderboard](scores.md) is separate. It only recognizes IDs from the bundled catalog.

## Investigating a difference

Start with a house, room, entry direction, held buttons and frame number. Compare the matching original C or Pascal routine with the Swift path. The [porting map](../../AGENTS.md#engine-architecture-sourcesengine) lists the files. Reproduce the difference with a small deterministic test, then inspect frames on either side of the change. Avoid using wall time for physics tests.
