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
