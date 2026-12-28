# Obstacle integration — pending implementation

Status: IN_PROGRESS. MT-01 V-FLT preview only. No flight evidence.

2026-12-28 probe, Lauterbrunnen bounds [7.9,46.585,7.915,46.6], z15: Buildings 6/6 tiles, 929 fragments, zero invalid geometries reported, height and height_min present on all 929, height range 1–15 m. Planet v4 38 accepted fragments, v3 6. DEM representative samples 973 across datasets. Counts are fragments, not unique buildings. Height provenance, vertical datum, completeness and rendered-map correspondence remain unverified.

Use existing MapTiler key and BlueSkyPRO- User-Agent; never store credentials in repository.

## OBS-01 implementation progress
- Native C++ decoder in `04_SOFTWARE/PLANNING/maptiler_buildings_decoder.*`: uncompressed MVT z14/z15 `building` polygons and multipolygons, ring coordinates in WGS84, optional 64-bit fragment IDs, approximate height and base height. Non-building layers excluded. Unknown heights remain unknown. Malformed payloads reject the entire tile. An absent building layer is distinct from a present empty layer.
- Synthetic MVT contract test added to standalone planning and HMI CTest; local standalone C++ compile/test passed. CI #1703: the synthetic decoder contract passed Linux and Windows; real provider tile decoding/acquisition still requires verification. No topological validation, conservative DEM bound, coverage, live download, cache, route integration or flight clearance is asserted.
- Live provider verification, freshness tracking and reconciliation of fragmented geometry are still pending.
- Schema: https://docs.maptiler.com/schema/buildings/ (approximate height attributes).
- Data attribution: © MapTiler © OpenStreetMap contributors.

## MT-01 V-FLT launch and return review, 2026-12-28

The Mavic 3E SIL fixture uses the existing MapTiler key, native Terrain RGB z14 cache and viewport-independent Buildings z15 requests. A change to the pad, work route, DEM snapshot or flight envelope invalidates the preview. No building cache is persisted. A missing tile, missing layer, missing roof height on the corridor, obstructed pad or excessive AGL blocks full replay. A present empty layer is usable only for this visual simulation.

- The pad is the planned takeoff point. Return assumes landing at that same point. Working waypoints, survey passes and turn generation remain unchanged.
- Both connectors include a vertical phase at the pad. Each horizontal leg uses its own constant visual elevation, bounded by terrain, building tops plus the route clearance and the corresponding work endpoint. A vertical transition at the working endpoint connects to the unchanged coverage profile. An occupied pad or an obstructed endpoint cannot be resolved by climbing through the obstacle.
- SIL assumptions include a 5 m lateral margin, conservative boxes at most 15 m apart, full fragment bounding boxes including holes, and extrema of the bilinear DEM support pixels. A leg over 10 km or more than 32 distinct building tiles blocks the request. The DEM coverage buffer is 150 m. Overestimation can cause rejection.
- The chart and map use the same preview heights. Distance is horizontal. Time includes vertical acceleration and climb/descent limits, cruise at capped reference speed and the original coverage estimate. Energy uses the reference average power, without wind or reserves. If the connectors fail, displayed coverage-only estimates do not enable replay.
- Only terrain and approximate building fragments are screened on these two legs. Wires, vegetation, cranes, unrecorded structures, airspace, aircraft dynamics at joins and survey-area obstacle clearance remain unverified. No result enters the canonical route, READY, RELEASED or command path.

Local verification covers the C++ vertical planner, legacy AGL builder, SIL transit and synthetic MVT contracts plus the Node route HMI contract. For Windows/Qt acceptance, compare a clear pad, a building on departure only, a building on return only and a blocked pad. Verify height changes, vertical lines in 3D and profile, totals and blocked replay on unavailable Buildings or DEM. Move the pad during download and confirm that the old result is discarded. Test the actual provider separately.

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
