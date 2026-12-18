# Glider handbook

[Play in a browser](https://mcchord.net/glider/) · [Mac releases](https://github.com/amcchord/glider-mac/releases) · [Project home](../README.md)

## Play

- [Your first flight](guide/play.md) — catch a vent, use a battery, fire a band and finish a house. Includes keyboard and controller layouts.
- [Screenshots and device controls](guide/platforms.md) — [Mac](guide/platforms.md#mac), [iPhone](guide/platforms.md#iphone), [Duo](guide/platforms.md#iphone-duo), [iPad](guide/platforms.md#ipad), [Watch](guide/platforms.md#apple-watch), [TV](guide/platforms.md#apple-tv) and [web](guide/platforms.md#web).
- [Saves, practice and scores](guide/play.md#saves-and-scores) — when a flight counts and what stays private.
- [Open or build a house](guide/houses.md) — choose a format, make a two-room house, test it and pass it to a friend.

## Develop

- [Build and test](development/build.md) — Xcode schemes, the WebAssembly build, local servers, tests and asset extraction.
- [How the port works](development/engine.md) — follow a frame through the Swift engine, read a house file and trace a Glider 4 link.
- [Host the scoreboards](development/scores.md) — optional PHP and SQLite setup, request examples, ranking rules, storage and failure cases.
- [Maintainer runbook](operations/RUNBOOK.md) · [Decisions](progress/DECISIONS.md) · [Release notes](releases/1.7.md)

## Credits and licenses

John Calhoun wrote the original games and created their art, sounds and music. Casady & Greene published them. Austin McChord adapted Glider for the web.

| Source | License |
| --- | --- |
| [Glider PRO](https://github.com/softdorothy/GliderPRO), including the C sources | [GPLv2](../GliderApp/Resources/Licenses/GliderPRO-GPLv2.md) |
| [Glider 4](https://github.com/softdorothy/Glider4), including the Pascal sources | [MIT](../GliderApp/Resources/Licenses/Glider4-MIT.txt) |

The web build includes [fflate](https://github.com/101arrowz/fflate) for compression. **Source & licenses** below the web player downloads the corresponding Swift and JavaScript sources, assets and license texts. The Swift toolchain is a separate download.
