# BlueSky PRO — practical acceptance, build 1686
Date: 2026-12-27. Source: operator's practical MT-01 / V-FLT test and screenshots.
Build baseline: `431f8dbe9c23765dd616cbc7baf8b7eb592d1f10`, CI run 52151209062.
Status: **OPEN / FIXES SUBMITTED / CI AND PRACTICAL RETEST REQUIRED**.
The following results are operator evidence, not replaced by automated tests.

| Priority | Acceptance criterion | Build 1686 |
|---|---|---|
| P0 | DEM download without errors | NOT TESTED |
| P0 | Terrain in vertical profile | FAIL |
| P0 | Elevated 3D trajectory | FAIL |
| P0 | Automatic terrain following | FAIL |
| P0 | Protective interlocks preserved | NOT CONF |
| P1 | Thin lines / route points | NOT CONF |
| P1 | Actual direction arrows | PASS |
| P1 | No point congestion on turns | PASS |
| P1 | Adaptive contrast satellite/day/night | PASS |
| P1 | No flicker when moving map | FAIL |
| P1 | Mouse waypoint acquisition | NOT CONF |
| P1 | Tablet waypoint acquisition | NOT CONF |
| P1 | No adjacent waypoint conflicts | PASS |
| P1 | Drag without map displacement | PASS |
| P1 | Map/profile synchronization | NOT CONF |
| P1 | Revalidation after edits | NOT TESTED |
| P1 | Horizontal route geometry preserved | FAIL |
| P1 | NOTAM 3D volumes not deformed | PASS |

Totals: 18 criteria; 6 PASS, 5 FAIL, 5 NOT CONF, 2 NOT TESTED.

## Findings and corrective changes
- Profile showed WAITING_FOR_CANONICAL_ROUTE although route/table contained waypoints. Route display used indexed Qt lists while DEM acquisition/editor required native JS arrays. Normalize indexed route and returned sample collections; accept a revision-matching V-FLT preview independently of canonical-controller availability. Differentiate missing service/route, invalid waypoints, lineage mismatch, credentials and acquisition errors. This is a source-level inconsistency; its occurrence on the deployed Qt runtime and actual provider response still require confirmation.
- No qualified DEM evidence is manufactured. MapTiler Terrain RGB at native source resolution remains the existing VISUAL_ONLY path; no zero-elevation substitution or release authorization. Revisions retain mission/route/input identity. Existing 3D elevated renderer and following planner consume only a candidate with matching samples.
- Motion optimization hid operational symbol layers as well as base-map labels; exclude BlueSky layers. Avoid unchanged point-source submissions on move end, sample contrast from a settled map. Normal line 1.15 px, point radius 1.5 px; preserve hit arbitration and warning styles.
- Profile horizontal zoom 1–32×, anchored wheel zoom, touchable zoom/pan/reset controls; map/profile selection follows the displayed distance axis. Clip chart to viewport; calculate altitude scale once per paint/hit operation.
- Correct metres-to-kilometres in route table and profile axis, incoming geometric course, compact altitude editing, advisory ground-track speed/time/elevation delta only when the existing terrain-following candidate supplies scenario data. Airspeed and energy remain uncomputed without appropriate source data. Advisory values marked SIL/no wind.
- Missing transit: separately show a dashed, unvalidated departure connector and assumed return to the takeoff point (current mission model has no independent landing position), with distances and a warning. No change to coverage swaths, optimizer, canonical geometry or flight release. This is a visual sketch only; full departure/landing route, trajectory/obstacle/airspace/energy validation and separate landing input are still OPEN.
- NOTAM delay: reuse valid in-memory OAuth tokens for the same credentials/environment with expiry margin, invalidate on environment changes/401/403. No reuse of NOTAM evidence between scopes and no change to freshness, filters, volume geometry or publication policy.
- Horizontal geometry FAIL persisted as an unresolved practical result: missing transit is addressed only as a sketch; verify coverage before and after edits against the original baseline. Do not mark PASS merely because coverage generator files are unchanged.

## Verification
Local: Node screen-space, contrast, indexed-list normalization/edit, geometry-preserving transit contracts PASS; extracted map-module JavaScript syntax PASS; standalone C++ terrain-following and download-policy tests PASS. QJSEngine QVariantList regression added for Qt CI. The local workspace lacks a working Qt6 compiler / QML lint tool, so full compilation and UI operation require CI and the Windows application.
No live DEM or NOTAM endpoint/credential test; no comparison of deployed timings or physical flight evidence.

## Next build acceptance
1. SET on the Swiss MT-01 scenario. Confirm terrain HTTP status, tile XYZ, image decode, cache and complete DEM samples; test missing/invalid credentials and partial tiles. No flight release.
2. Verify non-flat sampled terrain and 3D elevation consistent with profile; compare the actual candidate, conflict and altitude-limit behavior; confirm READY stays blocked without qualified terrain, route, NOTAM, weather, dynamics, energy and vehicle evidence.
3. Compare coverage coordinates before/after set/edit; explicitly test absent landing, provisional transit sketch, route revision invalidation, and full transit planning separately.
4. Repeat pan, zoom, tilt, rotate on satellite/day/night maps; no flicker, no deformed NOTAM; verify arrows, point density and mouse/tablet selection, drag and map/profile/table synchronization.
5. Profile zoom/pan/reset with 1,916+ points; compare calculated distance and course. Test altitude edits and matching re-acquisition; no stale terrain or released plan.
6. Compare first and second NOTAM request timing, token expiry/rejection, credential/environment changes and scope isolation.
