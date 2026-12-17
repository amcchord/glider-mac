# Glider 1.7 — December 16, 2026

Release candidate: `6497e06a89f8e0ec9b7986eb0f5c3d706f7f9dfc` on GitHub main.
The integration owner is coordinating the [quality pass](QUALITY-1.7.md).
Mac tests, iPhone and iPad UI suites, and four Duo simulator postures passed.
The landscape cover run exposed clipping in Pause and a missing list inset.
Both are fixed. All 299 local test executions passed. Check the final
companion keyboard job in [CI](https://github.com/amcchord/glider-mac/actions/runs/49958215902)
before publishing. The final game change only affects iOS; the Mac build
from `c501dc7` has identical sources.
Use the previous v1.6 GitHub asset for rollback. Do not replace local
installs, change existing release tags or submit a mobile build.
