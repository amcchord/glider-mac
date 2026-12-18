[Handbook](../README.md) · [Controls](play.md) · [Build from source](../development/build.md)

# Glider on each platform

The room is always 512 × 322 game pixels. What changes is where the score, controls and menus go. The examples below are a Mac game frame, Apple simulator captures and browser screenshots.

## Mac

[Download the Mac build](https://github.com/amcchord/glider-mac/releases/latest), unzip it, and open Glider. Select a house to start. Use **File → Open House…** (⌘O) for a file or **New House** (⌘N) to [build one](houses.md#mac-editor). The active game window gets controller input.

![Mac game frame: Slumberland’s opening room with the classic gray score strip](../media/mac-slumberland.png)

**Options → Controls…** (⌘⇧K) changes the four gameplay keys. Toggle music with ⌘⇧M and airflow with ⌘⇧A.

## iPhone

Use the two middle arrows to steer. Try holding the right arrow while tapping the lower **left** pad. The glider still boosts right. Tap the room to pause. The controls move below the room in portrait.

![The House on iPhone, with Fire, movement and Energize on each side](../../AppStore/screenshots/iphone-6.9/02-glider-four.png)

## iPhone Duo

Laptop mode dedicates the top pane to the entire room. Look below the fold for the score, Pause and controls. In book mode the two panes sit side by side. The layout follows the actual window division, so opening the device flat returns to one play area.

<img src="../../evidence/2026-11-17/duo-laptop-fullscreen.png" alt="Duo in laptop mode with the entire entryway above the hinge" width="360">

## iPad

Connect a hardware keyboard to give the room the space used by the touch controls. **Always show touch controls** keeps both available. The picture stays aligned to physical pixels; a narrow border is normal. The native app can import and explore houses. For touch editing, use the [web builder](houses.md#build-two-rooms-in-the-browser).

![Air Vents on a 13-inch iPad, with the status strip and side controls](../../AppStore/screenshots/ipad-13/01-classic-flight.png)

## Apple Watch

Hold an arrow or turn the Digital Crown to steer. Slide from an arrow
to the lightning bolt to energize or the ring to fire a rubber band
without releasing your direction. Tap the room to pause.

<img src="../../evidence/2026-12-16/watch-46-slumberland.png" alt="Slumberland on a 46 mm Apple Watch, with four controls below the room" width="224">

The Watch app is bundled with the iPhone app but plays independently. Choose **Save and exit** to keep a checkpoint.

## Apple TV

In the library, browse with Up and Down. Left and Right switch between
Glider 4 and Glider PRO. Select opens a house menu. Play/Pause starts
immediately or continues the saved flight. The Continue shortcut shows
the saved room and score.

In flight, hold Left or Right to steer, Select to energize and Play/Pause
to fire a band. Back pauses or resumes. See Controls for the gamepad
equivalents. Retry room after a loss starts unranked practice.

The default view uses the full screen height at the original room
proportions. The panel on the right shows the score and supplies. To use
the entire width, open **Display & sound → Full screen** before play or
while paused. This widens the room without cutting off any exits. Press
Back to check your score and supplies.

![The House at full height on Apple TV. A side panel shows points, gliders, energy and bands.](../../evidence/2026-12-17/tv-classic-in-flight.png)

[Compare Full screen](../../evidence/2026-12-17/tv-full-screen.png). Watch and TV use the bundled houses. Saves and scores stay on the device; tvOS may reclaim local storage.

## Web

[Play The House](https://mcchord.net/glider/?house=classic-the-house) or [open Slumberland](https://mcchord.net/glider/?house=pro-slumberland). **Copy link** shares a bundled house, never your save. Music starts with play. **Sound** has separate volume controls for music and effects.

On wide phones in landscape, room and score sit above the left thumb, Pause and supplies above the right. The room can use the full height between them. In portrait, both pads move below the room.

![The House using the full available height in landscape WebKit](../media/web-landscape.png)

![Landscape Pause with the flight summary, sound levels, airflow and game actions](../media/web-pause.png)
