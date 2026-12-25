# MT-01 — Virtual Flight passport model integration

Status: PENDING IMPLEMENTATION — 2026-12-25

Practical testing remains blocked before route generation. DJI Mavic 3E / Wide is assigned, but motion profile, flight safety envelope, terrain snapshot and route lineage are incomplete. Configuration and camera acceptance must be checked end-to-end, including downstream validators; the existing bridge already contains a narrowly scoped passport fixture exception.

## Required work
- Integrate a canonical virtual-only Mavic 3E passport model, with explicit source and revision. Separate manufacturer specifications from representative simulation assumptions.
- Bind motion class MULTIROTOR, speed references and limits, lateral acceleration and safety envelope to the exact virtual vehicle/configuration. Do not invent validated manufacturer or flight-test evidence.
- Introduce explicit simulation-only evidence semantics through dependent validators; preserve all physical-flight validation and release gates.
- Bind actual loaded DEM snapshot and datum, positive terrain clearance, route identity/version and calculation input lineage. Do not fabricate terrain evidence.
- Preserve NOTAM checks, weather, terrain collision prevention, and existing map rendering/cache. Keep SIL execution admission separate from planning; prohibit external flight-plan submission in Virtual Flight.
- Verify camera/configuration acceptance throughout the virtual pipeline without promoting reference data to operational approval.

## Acceptance
Run MT-01 from task selection, takeoff and AOI through SET, coverage generation, canonical route ingestion, terrain/profile synchronization and optimization. Verify safety constraints, explicit unresolved inputs, simulation-only provenance, and physical-mode rejection of simulation evidence. Confirm CI and practical Windows testing. READY must not be asserted without applicable validation; representative simulation is not flight evidence.

No executable changes in this checkpoint. Continue on main when implementation resources are available.
