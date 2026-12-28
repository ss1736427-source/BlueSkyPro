# Calculated HMI header and V-FLT visual preview start
Date: 2026-12-27.
Baseline: bc1a45ed43c4a97f145a1981bd0e94132b5e5662 (build 1688).
Status: IMPLEMENTED / LOCAL CONTRACT PASS / QT CI AND PRACTICAL ACCEPTANCE PENDING.

## HMI timing
- Remove static 10:30/11:48 defaults and default READY=true.
- V-FLT: current revision's representative performance calculation supplies TRIP (hh:mm:ss) and ETA (UTC). ETD from the existing UTC flight-profile input, TOT=ETD for coverage-only preview, since the provisional transit connectors are not part of a validated departure/landing route. Next-day ETA carries a +day indicator. Mark ETD as SIL/UTC.
- Physical/canonical: use the existing feasible weather trajectory's totalTimeS only when the route, weather snapshot/request and departure remain current. Do not invent a TOT. Unknown periods show a dash.
- These are read-only display values; do not alter ETA/NOTAM planning windows, actual flight release, or safety evaluation.

## START MISSION (green) in V-FLT
- The architecture contract requires shared lifecycle evidence and simulator admission before actual VIRTUAL READY/RELEASED/EXECUTION. The representative passport calculation is not sufficient, so keep those gates and physical START availability unchanged.
- Provide a separate green **START MISSION / VISUAL PREVIEW** control within the non-released virtual workspace only. It explicitly plays back the calculated route locally, not a simulator execution command, package, telemetry, or flight evidence.
- Enable the visual playback when the same mission/route/input revision has a complete current VISUAL_ONLY terrain-following candidate, a scenario performance estimate, valid planned UTC window, non-depleted estimated energy, and a scenario duration not exceeding the terrain planning limit. Show blocked reason where these inputs are missing or fail. No external submission, authorization or lifecycle transition is attempted.
- The playback uses the existing cumulative per-leg time and distance, at a clearly marked nominal 10x rate. An isolated map marker shows the horizontal projection (SIL, not live telemetry); the profile shows the local planned AGL marker. Stop/reset or finish at the end; changing route, terrain snapshot, timing, estimate, workspace or release state invalidates the session.
- No geometry re-generation, certified terrain promotion, flight authorization, simulated execution admission or actual UAV session is performed. Real/genuine simulator START remains subject to the existing missionReleased condition. Departure, return, weather-dependent and reserve calculations remain open as previously documented.

## Tests and practical acceptance
Local Node contracts PASS for UTC formatting, day rollover, missing/invalid inputs, window mismatch, performance and DEM identity, energy exhaustion, duration cap, playback interpolation, stale revision rejection, and separate START signal paths. Embedded map-module JS syntax PASS. Qt compilation and desktop/tablet operation are not verified locally.
Practical: compute a short feasible MT-01 coverage route, confirm ETD/TOT/TRIP/ETA reflect actual calculation; change ETD/route/terrain and confirm values update and old playback stops. Green action only for visual preview, marker moves and stops, no external submission or change to canonical READY/RELEASED. Test energy deficit, missing DEM and outdated time window. Confirm green START does not become enabled in physical workspace without actual release.

## V-FLT header readiness and active calculation warnings (2026-12-28)
- The header's SIL PREVIEW sector and the local visual START button share the same current readiness assessment; the sector shows NOT READY, READY, RUNNING or COMPLETE. Clicking it opens the existing mission profile. A genuinely released virtual workspace instead displays its canonical SIL READY status. Physical READY/RELEASED and START gates are unchanged.
- ETD is the entered UTC planning time; current-revision estimates supply TOT (coverage-only), TRIP and ETA. During local playback TRIP becomes REMAIN, using the same simulated playhead as the profile and UAV card, and shows zero on completion. Old route/schedule/playhead data cannot be reused. The local playback rate remains unchanged.
- WARNING and the message list use active calculation blockers in V-FLT, not demonstration C2/wind/battery messages. All known blockers of the current preview are counted once; closing a message does not acknowledge away an active condition. They clear on recalculation. The physical message source is unchanged.
- Regression: missing calculation, valid UTC, active and completed replay, stale route/input and departure, simultaneous blockers and duplicate suppression, canonical release isolation and display-only binding. Practical acceptance: check NOT READY with missing inputs; correct inputs to READY and no local warnings, start/stop and complete playback, change route or ETD while running, open WARNING and READY, and return to physical workspace.
- This is local visualization, not simulator admission or flight evidence; it does not add obstacle-validation, weather validation, or change mission admission.
