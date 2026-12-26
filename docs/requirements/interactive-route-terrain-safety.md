# Interactive route and terrain safety requirements

Status: approved requirement, implementation verification pending. Applies to all mission templates, AUTO and MANUAL, real and Virtual Flight.

## Shared model
- Map and vertical profile shall use one authoritative route model and one consistent DEM snapshot. Route points shall retain stable IDs and WGS 84 geographic coordinates. Altitude reference and DEM vertical datum shall be explicit and reconciled before validation.
- Map edits shall update the profile; profile altitude edits shall update the 3D route. Selection shall synchronize in both directions.

## Terrain safety and correction
- Validate the entire trajectory, including segments and turns, against terrain and obstacles with required clearance and uncertainty margins; never validate waypoints alone. Missing or invalid terrain evidence blocks readiness.
- AUTO: prioritize safe correction over rejection. Adjust altitude or reroute within aircraft performance, airspace/NOTAM, weather, energy and mission constraints. If no feasible solution exists, mark BLOCKED.
- MANUAL: constrain unsafe edits or offer a safe correction; require pilot confirmation of proposed correction. Reject unsafe edits when no acceptable solution exists. Retain the last accepted geometry on rejection.
- Recalculate profile, distance, duration and energy after accepted edits. Invalidate stale validation and readiness on any route or relevant environment change. Never grant READY to an unsafe or unvalidated trajectory.
- Use existing shared validators and optimizer; avoid duplicate computation. Virtual Flight remains separate from real flight and does not authorize flight release.

## Acceptance
- Drag a waypoint in mountainous terrain; map and profile agree on coordinates and altitude.
- Edit altitude on profile; map updates.
- Attempt terrain intersection between waypoints and on turns: AUTO corrects if feasible; MANUAL offers safe correction or rejects; infeasible cases cannot reach READY.
- Verify NOTAM, aircraft limits, clearance and energy after correction; missing DEM blocks readiness.
- Exercise MT-01 first, then apply the same contract to all templates.

## Mandatory fly-through points
- Preserve existing route-bound mandatory point identity and position when marking a waypoint mandatory (historical commits 40a3e555 and db3b7b24). Existing mandatory points must be visible in the profile and route table (8dcfd7e9).
- Provide canonical operations to mark an existing waypoint mandatory and insert a new mandatory point from map or profile. Resolve profile position to real route coordinates and explicit altitude reference; never create UI-only constraints. Prevent duplicates and preserve route sequence.
- Mandatory points are hard mission constraints: AUTO optimization and terrain correction shall preserve their required coordinates, altitude constraints and sequence; MANUAL changes require explicit user action. If constraints cannot be satisfied safely, mark BLOCKED and explain the conflict. Do not silently delete or relocate mandatory points.
- Synchronize accepted creation, edits and deletion across map, profile and table; invalidate readiness and recalculate. Explicit deletion must respect existing controller constraints.
- Audit baseline: MissionProfileWindow.qml addMandatoryPoint returns -1 pending canonical insertion API; existing altitude editing and removal call RouteController. Creation and optimizer enforcement are not verified. Historical commits 35a05a21 and 02e9fccd cover removal and flag validation. Recover any additional historical creation conditions before implementation; this section does not supersede them.
- Acceptance: mark an existing point without moving it; insert from map and profile; verify stable identity, coordinates, sequence, no duplicates, and mandatory fly-through after optimization; verify infeasible constraints block READY.

## Sequential mission geometry HMI and takeoff origin
- Show only the next applicable command after successful completion of the preceding step: takeoff origin, geometry selection, object construction, finish, SET. Allow back navigation without discarding still-valid inputs. Adapt to side panels without overlap.
- A single map click sets takeoff origin automatically in WGS 84, without confirmation; obtain surface elevation from DEM. Use a red spherical-head metallic pin with its tip anchored to the exact surface position in 2D/3D and constant screen size. Dragging updates coordinates.
- Right-click the pin to open a discreet single-line editable coordinate field, sized to its content with minimal padding, dark translucent background (70% opacity), no heading or buttons. Example: 46.574000°N 007.909000°E. Support manual input and clipboard paste; validate coordinates; Enter applies and closes, Esc cancels. Outside click closes without committing unfinished edits.
- Synchronize origin with mission model, map and profile; invalidate previous validation and dependent calculations on accepted changes. Apply to all 13 templates in real and Virtual Flight modes. Implementation and runtime verification pending.

## Automatic working altitude for MT-01
- Remove mandatory manual TARGET AGL input from the primary geometry workflow for MT-01; do not use a fixed default altitude as a substitute for calculation.
- Determine working altitude automatically from assigned camera calibration/parameters, required GSD, image overlap and coverage, terrain/obstacles, aircraft performance, airspace restrictions and safety margins. Reconcile vertical references and validate the full trajectory. Request only missing essential inputs; block readiness if no safe feasible solution or required evidence is unavailable.
- Display calculated altitude on the vertical profile. Manual profile edits require renewed safety and imaging-quality validation; do not silently degrade mission requirements.
- Generalize the principle of automatic determination of reliably derivable parameters to all templates, without removing template-specific essential inputs. Applies to real and Virtual Flight. Implementation and runtime verification pending.

## Virtual Flight visual terrain screening (MT-01)

- MapTiler Terrain RGB visual samples now include the advisory geometric trajectory height calculated from ground elevation plus endpoint AGL, interpolated between waypoints, and sampled clearance. A nonpositive gap is an intersection; a gap below the requested minimum is an advisory shortfall. NoData fails the entire sampling request. Unsupported references/vertical-only altitude changes cannot be compared.
- The profile overlays that trajectory on the same visual elevation scale as terrain, marks intersections red and shortfalls amber, colors the corresponding waypoint-to-waypoint segments on the map, and displays the minimum sampled gap. Route AGL remains separately labeled. Route revision and altitude/reference/clearance are included in sample snapshot identity.
- This is not a continuous terrain/obstacle assurance, a qualified DEM validation, correction, canonical route admission or flight release. Positive visual gaps do not establish safe clearance. Qualified terrain/obstacle evidence, correction within all constraints and revalidation remain required for operational readiness.

## MT-01 automatic terrain-following design profile

- On the Mavic 3E / Wide V-FLT sandbox only, generate a separate, automatically calculated visual profile from the same route-bound terrain samples. Every original coordinate, mandatory waypoint and target AGL is preserved. The profile uses a shape-preserving C1 cubic through ground elevation plus the camera-derived target AGL. The sampled ground model is not a continuous terrain or obstacle guarantee.
- Choose one no-wind scenario ground speed not greater than the original segment speeds; reduce it in advance using analytic maxima of cubic vertical velocity and acceleration over each interval. Reject if below scenario minimum, outside altitude bounds, or longer than the mission time window / 45-minute published no-wind ceiling. Route-only duration is not endurance or energy validation.
- DJI Mavic 3E Normal-mode specifications: 15 m/s horizontal and 6 m/s ascent/descent maxima ([manufacturer](https://enterprise.dji.com/mavic-3-enterprise/specs)). SIL uses 3 m/s each for ascent/descent and 1 m/s² vertical acceleration as intentionally reduced scenario assumptions, not simultaneous-flight-performance evidence. The 1 m/s path minimum is the existing SIL assumption.
- The profile shows the original conflict alongside the corrected candidate and recalculated route time. The 2D horizontal path is unchanged. The result remains VISUAL_ONLY / DERIVED_SCENARIO, never a canonical route, flight release or proof of imaging-quality compliance between samples. Full DEM and obstacle qualification, continuous clearance, GSD/overlap, NOTAM, wind, energy, takeoff/recovery, and independently validated dynamics remain gates. No lateral reroute is implemented in this stage; infeasible cases are blocked.

## Interactive MT-01 V-FLT draft

- The simulator preview now has a single revision-bound editable draft separate from canonical RouteController storage. Map drag requests and selections travel through WebChannel without modifying the canonical route. Profile altitude changes and table entries use the same draft. New base mission/route revisions discard old drafts and stale events.
- Original waypoint IDs and order are retained; endpoints are protected. Double-click an existing profile point to mark it mandatory, or a segment to insert a geodesically interpolated mandatory point. Right-click a mandatory draft point to unmark it without deleting route geometry. Manual interior coordinate/altitude edits are explicit. Selection follows stable IDs across map, profile and table.
- On release of a valid drag, rebuild the horizontal segment distances, invalidate speed profile and trajectory-completion state, advance route/input revision, cancel the old terrain request and recalculate on the new revision. A deviation from the camera target AGL reports a GSD/coverage conflict instead of silently claiming valid mapping. Retain the original mission source; edited coverage, turns, airspace, energy and release remain unvalidated.
- The 3D map's existing Mercator custom-layer height convention displays a visual-only elevated line using the same route-bound sample elevations as the terrain-following profile; no extra DEM source. The layer is hidden during drag and on revision mismatch, and is omitted when terrain following is blocked. The 2D ground trace and editable point markers remain distinct.
- Scope: MT-01 SIL preview; no canonical insertion/mandatory-mark API, lateral reroute, persistence of draft across mission replacement or validated operational 3D clearance. The shared map/controller paths remain subject to Windows HMI runtime acceptance.

## MT-01 bounded automatic lateral replanning (V-FLT)

When the initial camera-derived, terrain-following design fails the vertical-dynamics or route-duration scenario, retain the original preview and evaluate the independently generated perpendicular coverage plan, if both orientations were feasible in the original MT-01 geometry pipeline. No arbitrary displacement of existing camera swaths is allowed. The alternate uses the same mission/AOI, camera target AGL, NOTAM snapshot and scenario dynamics; it carries its own route and input revision. It is published only after the current visual terrain sampler returns a complete candidate and passes revision/provenance checks. NoData or infeasible alternate leaves the original preview blocked.

This is bounded **coverage replanning**, not local obstacle avoidance or a proof of clearance. The generated provisional coverage endpoints can change between orientations; operator-edited/mandatory draft geometry is not replaced automatically. Qualified obstacle/DEM inputs, arbitrary local detours with turn and overlap checks, canonical ingestion, wind, energy, flight authorization and practical Windows acceptance remain pending. No new DEM provider is used.
