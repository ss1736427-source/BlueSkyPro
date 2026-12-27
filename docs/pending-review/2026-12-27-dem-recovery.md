# P0 — DEM recovery
Status: REVIEW_REQUIRED / NOT_IMPLEMENTED / NOT_TESTED
Evidence: TERRAIN_TILE_DOWNLOAD_FAILED during MT-01 V-FLT; horizontal route exists, terrain and altitude profile unavailable.
Check current DEM provider and native 30 m resolution, authorization, HTTP status and response type, XYZ coordinates, decoding and no-data handling, cache validity. Never log credentials or substitute zero heights. Preserve horizontal geometry, NOTAM/weather logic and all safety gates. Acceptance: complete valid DEM coverage along route, terrain profile and altitude trajectory, verified failure blocking; CI and practical MT-01 test required.
