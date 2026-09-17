# Mobile flight-panel review

Version 1.3 replaces app-owned mobile notices with a paper-and-ink flight log.
The system file picker and software keyboard intentionally remain native.

Screenshots are actual simulator captures, not mockups:

- iPhone 17 Pro: pause, results, import error, practice confirmation, keyboard,
  and the retained Glider 4 death animation with its new action strip.
- iPad mini: landscape pause and portrait flight-school help at accessibility
  text size.
- iPad Pro 13-inch: landscape pause, portrait help at accessibility text size,
  and high-score name editing above the software keyboard.

Mobile UI tests exercise actions as well as appearance: save feedback clears
on resume; ending a run requires confirmation; score/practice back navigation
returns to results; Return during name entry cannot restart the game. The
name editor focuses on the name and Done action while editing, keeping both
reachable above a landscape phone keyboard.

Complete screenshot sets and test results are retained locally under
`DerivedData/FlightPanels/`; selected examples here keep the release review
small. Results, release identifiers, and validation limits are recorded in
`docs/progress/JOURNAL.md`.
