# Quality checklist, November 17, 2026

Starting revision `d1005fe`. Review began at 18:35 Eastern with a four-hour limit. Check items against the app's normal entry points and repeat the review after integration.

- [x] Adapt the playfield, controls, scoreboard, picker, and dialogs to available Duo display regions. Check asymmetric safe areas and active touches during resizing with geometry tests.
- [ ] Build and test on Apple's iPhone Duo simulator with the 27.1 SDK. Exercise iPhone and iPad layouts locally.
- [x] Preserve imported houses across launches and distinguish different houses that share a title. Protect existing saves during failed writes and conversions.
- [x] Preserve unsaved editor state and house resources through Try Out and return to the same editor.
- [x] Match Glider 4 visit-local thermostat and bonus state, switch hit areas, and pickup movement to Pascal. Recheck transitions, grease, lighting and PRO house round trips.
- [ ] Return from keyboard settings to the screen that opened them. Remove decorative dialog copy and keep controls reachable at large text sizes.
- [ ] Address Mac save feedback, input on focus loss, and accidental restarts. Check control remapping and pause/resume.
- [ ] Audit audio and rendering for issues observable with bundled or imported assets.
- [ ] Verify the release version, user documentation, platform builds, tests, and GitHub release download.

Second-pass findings:

- [x] Keep the actual grease spill's visible and collision extents aligned when airflow changes.
- [x] Keep disabled or reforming gliders from collecting prizes. Resolve an open-wall exit before applying the old room’s hazards.
- [x] Preserve imported and bundled audio pitch and duration despite different sample rates. Verify all bundled WAVs can be decoded in the shared playback format.
- [x] Prevent older archives being overwritten on release. Include both upstream license notices in both apps.
- [ ] Inspect Duo poses in Device Hub. Repeat the initial Duo keyboard-remapping failure and verify the fix.
- [ ] Compare the original Glider 4 plane, fan turn and shredder art in real rooms. Audit destination links across the complete bundled house catalog.
- [ ] Prevent repeated score submissions when returning to a finished run’s checkpoint. Gate all gameplay input behind pause and other panels.
- [ ] Handle Finder and Files opening a house without replacing unsaved work.
