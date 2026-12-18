[Handbook](../README.md) · [Flight controls](play.md) · [File formats](../development/engine.md#houses-on-disk)

# Open, build and share a house

A house is a set of rooms, the paths between them, and sometimes its own images and sounds. A web link selects a bundled house. To send someone a house you made, send the downloaded file instead.

## Pick a format

| | Glider 4 | Glider PRO |
| --- | --- | --- |
| Layout | One row; consecutive rooms | Floors and suites, with gaps |
| Space per room | 16 object slots plus flying hazards | 24 object slots |
| Finish | Reach the exit | Collect all the stars |
| New web download | One `.glider4` or a ZIP of linked files | A `.house` file |

[The House](https://mcchord.net/glider/?house=classic-the-house) has 63 rooms, although a Glider 4 file holds only 40. Room 41 starts the second file. The web builder creates these links automatically, up to 328 rooms. Keep the names of the parts intact, even if you rename the ZIP.

## Build two rooms in the browser

1. Open [Glider](https://mcchord.net/glider/) and choose **Houses → New house → Glider 4**. Give it a name. Leave **Add starter vents** on.
2. In **Add**, select an object, then tap the floor where you want to put it. On a phone, drag while watching the magnified landing point. Release to commit, then use **Object** for one-pixel adjustments. Vents and stairs stay on the floor.
3. Choose **+ Room** and name it Kitchen. The first room opens right into the second. Put a clock in reach of the glider. Leave the last room’s right exit open.
4. Select Entryway in the map and choose **Test room**. Fly through both rooms. Pause and choose **Editor** to return. A test doesn’t replace a checkpoint or post a score.
5. Choose **Download**. Reopen the download with **Houses → Open file** to check it before sharing.

![Web editor on iPad, with Entryway and Kitchen connected on the map](../../evidence/2026-12-18/web-builder-tablet.png)

[See the phone magnifier](../../evidence/2026-12-18/web-touch-place.png) · [See the expanded map](../../evidence/2026-12-18/web-builder-map.png)

For PRO, pick a neighboring square in the map. **Open the adjoining walls** connects side-by-side rooms. Use stairs or ducts between floors. Drag the starting glider to set its position. In the expanded map, cyan marks matching openings; orange marks an open wall without a matching neighbor.

## Mac editor

Choose **File → New House** or open a PRO house for editing. Use the map to pick a room. Add an object from the palette, drag it in the canvas and set its properties in the inspector. Check any switch or transport destination, then **Try Out** the room. Use **Save As…** (⌘⇧S) to preserve the original.

## Opening a house from someone else

- **Browser:** drop a file onto the library or choose **Houses → Open file**. For linked files, select all parts together or open their ZIP. **Edit copy** keeps the bundled original intact.
- **Mac, iPhone and iPad:** open the house file, an unpacked `.glider-house` folder, or a folder containing the linked parts. Use the house explorer to find a room by name or number.
- **Watch and TV:** the library contains the bundled houses only.

If a custom house loses its artwork, look for the original package with `house.dat`, images and sounds. Keep the whole package. The web editor exports some converted Glider 4 originals as a `.glider-house` ZIP to preserve data the raw writer can’t reproduce.

Local browser drafts are stored with site data. Download a copy before clearing that data or switching browsers. Editing a draft clears the old flight progress for that copy.
