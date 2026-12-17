# Quality checklist, November 17, 2026

Starting revision `d1005fe`. Review began at 18:35 Eastern with a four-hour limit. Check items against the app's normal entry points and repeat the review after integration.

- [x] Adapt the playfield, controls, scoreboard, picker, and dialogs to available Duo display regions. Check asymmetric safe areas and active touches during resizing with geometry tests.
- [x] Build with Duo-aware SDKs and test Apple's iPhone Duo simulator on iOS 27.1 and 27.2. Exercise iPhone and iPad layouts locally.
- [x] Preserve imported houses across launches and distinguish different houses that share a title. Protect existing saves during failed writes and conversions.
- [x] Preserve unsaved editor state and house resources through Try Out and return to the same editor.
- [x] Review Glider 4 thermostat and bonus state, switch hit areas, and pickup movement. Recheck transitions, grease, lighting and PRO house round trips. The [1.7 follow-up](QUALITY-1.7.md) corrects the original visit-local assumption for restored airflow and spent items.
- [x] Return from keyboard settings to the screen that opened them. Remove decorative dialog copy and keep controls reachable at large text sizes.
- [x] Address Mac save feedback, input on focus loss, and accidental restarts. Check control remapping and pause/resume.
- [x] Audit audio and rendering for issues observable with bundled or imported assets.
- [x] Verify the release version, user documentation, platform builds, tests, and GitHub release download.

Second-pass findings:

- [x] Keep the actual grease spill's visible and collision extents aligned when airflow changes.
- [x] Keep disabled or reforming gliders from collecting prizes. Resolve an open-wall exit before applying the old room’s hazards.
- [x] Preserve imported and bundled audio pitch and duration despite different sample rates. Verify all bundled WAVs can be decoded in the shared playback format.
- [x] Prevent older archives being overwritten on release. Include both upstream license notices in both apps.
- [x] Inspect Duo poses in Device Hub. Reproduce the synthetic-key failure in a native field and verify real-key remapping, persistence, pause, and results in Device Hub.
- [x] Compare the original Glider 4 plane, fan turn and shredder art in real rooms. Audit destination links across the complete bundled house catalog.
- [x] Prevent repeated score submissions when returning to a finished run’s checkpoint. Gate all gameplay input behind pause and other panels.
- [x] Handle Finder and Files opening a house without replacing unsaved work.

Follow-up review:

- [x] Make the entire house map searchable and operable without pinching or panning. Keep zoom centered on its anchor, avoid drawing rooms outside the viewport, and use one set of cached room bounds/indexes.
- [x] Prevent a dark PRO room's outlets from briefly showing a lit wall plate. Check acceleration and deceleration against Player.c.
- [x] Route controllers to the active window on Mac and mobile. Require release of held buttons when resuming or transferring windows.
- [x] Cache missing optional sprites per store and invalidate them when house artwork changes.
- [x] Keep development score fixtures out of the distributed binary. Check upstream license notices, universal Mac architectures and the release signing workflow.
