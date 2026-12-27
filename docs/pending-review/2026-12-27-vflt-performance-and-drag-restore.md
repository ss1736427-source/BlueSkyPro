# V-FLT reference performance and transactional route drag
Date: 2026-12-27. Baseline: 65c2e76ee567d0a4652bcc4016ff3c3eec45a6aa / build 1687.
Status: IMPLEMENTED / LOCAL CONTRACTS PASS / QT CI AND PRACTICAL ACCEPTANCE PENDING.

## V-FLT scenario calculations
Operator requested calculated speed, time and energy in Virtual Flight when qualified flight inputs are not available.

- Applies only to the MT-01 SIL Mavic 3E standard passport fixture, never a physical aircraft or canonical validation input.
- Exact waypoint/segment identity, route/mission revision and selected fixture passport are required. Use geometric distance and each leg's nominal speed, bounded by the passport's horizontal speed and a matching terrain candidate, when available.
- Zero-wind representative scenario: calculated air-relative and ground track speed are equal; time is accumulated per incoming leg. The first row represents the first planned leg and elapsed time zero.
- Standard battery 77 Wh, manufacturer's reference flight time 45 minutes, existing passport MAVIC-3E-STANDARD-PASSPORT-002. Constant average reference power 77 Wh / 0.75 h = 102.6667 W. Estimated remaining energy starts at 100% and cannot fall below zero. Total required energy is not capped; an estimate exceeding 100% explicitly indicates depletion/deficit.
- Results are marked DERIVED_SCENARIO / SIL. Source: existing passport's manufacturer reference. This is an unqualified simple locomotion/time-budget model; no acceleration, vertical climb power, wind, battery degradation, payload/dwell loads, reserve, departure/landing or unvalidated transit sketch. It is not an airworthiness or Return Feasibility assessment. The separate terrain/NOTAM/weather/vehicle/release blockers remain unchanged.
- Recompute presentation values on actual route revision or matching terrain speed change. Do not trigger mission validation from the estimate itself.

## Transactional drag / exact return
- Map starts a temporary drag from the *exact* captured coordinate and data snapshot, including route conflict warnings, current revision, and capture offset.
- Pointer returning within 6 CSS px (mouse) / 12 CSS px (single touch) of the start is snapped to the exact original coordinate; original geometry and warnings are restored while the pointer remains captured. The original 3D trajectory may render again while snapped.
- Releasing at the original location, clicking, Escape, touch cancellation, lost focus or release outside the map does not publish a route edit or change its revision. No recalculation, DEM reload or validation invalidation is triggered by this gesture. An independently changed route revision wins over an old drag.
- Only a genuine release outside the origin zone invokes the existing edit path. No change to point arbitration or horizontal route generation.
- Profile altitude drag has a 6 px return zone and rechecks waypoint identity, precise origin altitude and route revision at release. No rounding-only edit on return.
- Snap zone remains tied to the captured point; it does not snap to nearby points. This is an uncommitted-gesture cancellation, not rollback of a previously committed route edit.

## Verification / practical acceptance
Local Node contracts PASS: reference calculation, terrain speed cap, energy depletion, rejecting invalid/non-SIL inputs; exact restoration with warnings, mouse/touch snap boundaries, click/cancel, genuine edit and stale revision. Embedded map JavaScript syntax PASS.
Qt CI and deployed HMI test remain pending. Test 2D and 3D mouse / tablet, intentionally drag away then back and release. Verify route version, mission version, DEM snapshot, profile, status and network request count are unchanged. Drag outside the zone and verify exactly one edit and the original revalidation chain. Repeat on profile altitude drag. Verify speed/time/energy for the initial route and after terrain/route changes, including visible deficit if energy demand exceeds 100%.
