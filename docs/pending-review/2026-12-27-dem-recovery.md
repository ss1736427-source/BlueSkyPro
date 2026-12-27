# P0 — DEM recovery
Status: PARTIAL_IMPLEMENTATION / LOCAL_CONTRACT_PASS / CI_AND_LIVE_DEM_PENDING
Evidence: TERRAIN_TILE_DOWNLOAD_FAILED during MT-01 V-FLT; horizontal route exists, terrain and altitude profile unavailable.
Check current DEM provider and native 30 m resolution, authorization, HTTP status and response type, XYZ coordinates, decoding and no-data handling, cache validity. Never log credentials or substitute zero heights. Preserve horizontal geometry, NOTAM/weather logic and all safety gates. Acceptance: complete valid DEM coverage along route, terrain profile and altitude trajectory, verified failure blocking; CI and practical MT-01 test required.

## Implementation checkpoint
- Confirmed the existing provider path, tile format and zoom range against MapTiler Terrain RGB documentation: https://docs.maptiler.com/schema-raster/terrain-rgb/ (global 30 m source grid; not a vertical accuracy guarantee).
- Added distinct HTTP/network failure diagnostics (including authorization, rate limit, provider, timeout, payload and XYZ), bounded retry backoff, key whitespace handling, cache age validation and a busy-route lineage guard. Reject non-opaque terrain pixels.
- Standalone C++ failure-policy checks and existing terrain-following profile test passed. No actual MapTiler response with the deployed credential or Qt6 compilation was available locally; the actual cause of the original download failure is still unconfirmed.
- Remaining: full Qt CI, live terrain acquisition/decoding, profile and practical MT-01 acceptance. Keep VISUAL_ONLY evidence and all flight gates.
