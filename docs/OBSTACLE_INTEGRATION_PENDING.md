# Obstacle integration — pending implementation

Status: IN_PROGRESS (native MVT decoder). Diagnostic only; not flight evidence.

2026-12-28 probe, Lauterbrunnen bounds [7.9,46.585,7.915,46.6], z15: Buildings 6/6 tiles, 929 fragments, zero invalid geometries reported, height and height_min present on all 929, height range 1–15 m. Planet v4 38 accepted fragments, v3 6. DEM representative samples 973 across datasets. Counts are fragments, not unique buildings. Height provenance, vertical datum, completeness and rendered-map correspondence remain unverified.

Use existing MapTiler key and BlueSkyPRO- User-Agent; never store credentials in repository.

## OBS-01 implementation progress
- Native C++ decoder in `04_SOFTWARE/PLANNING/maptiler_buildings_decoder.*`: uncompressed MVT z14/z15 `building` polygons and multipolygons, ring coordinates in WGS84, optional 64-bit fragment IDs, approximate height and base height. Non-building layers excluded. Unknown heights remain unknown. Malformed payloads reject the entire tile. An absent building layer is distinct from a present empty layer.
- Synthetic MVT contract test added to standalone planning and HMI CTest; local standalone C++ compile/test passed. CI #1703: the synthetic decoder contract passed Linux and Windows; real provider tile decoding/acquisition still requires verification. No topological validation, conservative DEM bound, coverage, live download, cache, route integration or flight clearance is asserted.
- Next: implement live acquisition with the existing MapTiler credential, source tiles independent of viewport, bounded tile requests and coverage/freshness tracking. Keep raw fragments until topology/identity reconciliation. Do not infer verified obstacle heights from display attributes.
- Schema: https://docs.maptiler.com/schema/buildings/ (approximate height attributes).
- Data attribution: © MapTiler © OpenStreetMap contributors.

## Pending P0 acceptance tasks
- OBS-01 Buildings source independent of viewport.
- OBS-02 Merge tile fragments with geometry and identity checks.
- OBS-03 Cache with coverage and freshness metadata.
- OBS-04 Conservative terrain bounds under footprints, common vertical datum.
- OBS-05 Protective volumes with uncertainty and UAV clearance.
- OBS-06 Continuous trajectory corridor collision validation.
- OBS-07 Vertical avoidance within vehicle and airspace limits.
- OBS-08 Horizontal avoidance within mission and vehicle limits.
- OBS-09 Combined avoidance and feasible candidate ranking.
- OBS-10 Synchronized map and vertical profile.
- OBS-11 Invalidate READY and revalidate after edits.
- OBS-12 Recalculate energy, time, GSD and coverage.

SIL only until source quality and coverage are validated. Missing data must not be interpreted as obstacle absence. No runtime flight integration or full build verification is claimed by this document.
