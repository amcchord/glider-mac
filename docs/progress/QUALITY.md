# Quality checklist, November 17, 2026

Starting revision `d1005fe`. Review began at 18:35 Eastern with a four-hour limit. Check items against the app's normal entry points and repeat the review after integration.

- [ ] Adapt the playfield, controls, scoreboard and picker to Duo's outer display, inner display, and narrow windows. Check asymmetric safe areas and active touches during resizing.
- [ ] Build and test on Apple's iPhone Duo simulator with the 27.1 SDK. Exercise iPhone and iPad layouts locally.
- [ ] Preserve imported houses across launches and distinguish different houses that share a title. Protect existing saves during failed writes and conversions.
- [ ] Preserve unsaved editor state and house resources through Try Out and return to the same editor.
- [ ] Match Glider 4 visit-local thermostat and bonus state, switch hit areas, and pickup movement to Pascal. Recheck transitions, grease, lighting and PRO house round trips.
- [ ] Return from keyboard settings to the screen that opened them. Remove decorative dialog copy and keep controls reachable at large text sizes.
- [ ] Address Mac save feedback, input on focus loss, and accidental restarts. Check control remapping and pause/resume.
- [ ] Audit audio and rendering for issues observable with bundled or imported assets.
- [ ] Verify the release version, user documentation, platform builds, tests, and GitHub release download.
