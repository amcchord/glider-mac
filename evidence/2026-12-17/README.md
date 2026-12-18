# Glider 1.7 on Apple TV

Unmodified UI test screenshots from `7710a12`, tvOS 27.3 simulators.
Tests ran at both resolutions. These are not physical TV captures.

- [House library](tv-library-pro.png) · [Glider 4 in flight](tv-classic-in-flight.png)
  · [Pause](tv-paused.png) · [High scores](tv-scores.png) (1920 × 1080).
- [Original proportions](tv-original.png) and [Full screen](tv-full-screen.png)
  show the same PRO room at 3840 × 2160. The first uses test data to
  exercise a long title, a nine-digit score and large supply counts.
  The second widens the room to fill the screen. Press Back for the score.

At 1080p, the room grew from about 1418 × 892 in the
[previous build](../2026-12-16/tv-house.png) to 1717 × 1080 with
the side panel. That gives the room about 46% more area. On hardware,
check that the TV shows all four edges and that remote input stops
when released.
