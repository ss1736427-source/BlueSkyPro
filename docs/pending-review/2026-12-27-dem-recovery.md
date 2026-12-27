# P0 — DEM recovery
Status: AUTHORIZATION_FAILURE_CONFIRMED / NATIVE_CREDENTIAL_SEPARATED / CI_AND_LIVE_DEM_PENDING
Evidence: TERRAIN_TILE_DOWNLOAD_FAILED during MT-01 V-FLT; horizontal route exists, terrain and altitude profile unavailable.
Check current DEM provider and native 30 m resolution, authorization, HTTP status and response type, XYZ coordinates, decoding and no-data handling, cache validity. Never log credentials or substitute zero heights. Preserve horizontal geometry, NOTAM/weather logic and all safety gates. Acceptance: complete valid DEM coverage along route, terrain profile and altitude trajectory, verified failure blocking; CI and practical MT-01 test required.

## Implementation checkpoint
- Confirmed the existing provider path, tile format and zoom range against MapTiler Terrain RGB documentation: https://docs.maptiler.com/schema-raster/terrain-rgb/ (global 30 m source grid; not a vertical accuracy guarantee).
- Added distinct HTTP/network failure diagnostics (including authorization, rate limit, provider, timeout, payload and XYZ), bounded retry backoff, key whitespace handling, cache age validation and a busy-route lineage guard. Reject non-opaque terrain pixels.
- Standalone C++ failure-policy checks and existing terrain-following profile test passed. No actual MapTiler response with the deployed credential or Qt6 compilation was available locally; the actual cause of the original download failure is still unconfirmed.
- Remaining: full Qt CI, live terrain acquisition/decoding, profile and practical MT-01 acceptance. Keep VISUAL_ONLY evidence and all flight gates.

## Practical evidence (27.12.2026 20:12 UTC, build 1691)
- Profile shows `TERRAIN_TILE_AUTHORIZATION_FAILED [HTTP 403; NET 201; XYZ 14/8548/5784]`. No DEM payload/height profile; terrain-following remains blocked. HTTP rejection precedes decoding. The exact provider-side restriction is not known.
- Root cause in client configuration: the native terrain service was wired to the browser map key, with no independently configurable desktop credential.
- Introduce dedicated native credential: `BLUESKY_MAPTILER_DEM_API_KEY`, then Windows Credential Manager slot `maptiler_dem`, then existing shared key only if neither dedicated credential is configured. ADMIN → Внешние интеграции → Рельеф и препятствия → DEM 30 m / MAPTILER. Restart after saving. Native request identifies itself as `BlueSkyPRO-DEM/1.0`; do not spoof website origins, relax map restrictions or retry a rejected credential.
- Provider key guidance: https://docs.maptiler.com/guides/developer/credentials/api-key/ and https://docs.maptiler.com/cloud/admin-api/open-api/ . Provision a separate permitted native key (check client restriction and provider entitlement/account status). Key saving is not verification. Never share credentials in screenshots, logs or Git.
- Local verification: standalone C++ credential/download policy, existing terrain-following profile unit test and Node route HMI contracts PASS. Qt build and real provider response pending. XYZ is in the neighboring local tile row to the visible waypoint coordinates; precise route-wide coverage requires the route snapshot.
- Acceptance: same MT-01 route using a permitted native key; actual HTTP 200 and valid decoded tiles at z14 including 14/8548/5784, non-flat terrain profile where terrain varies, consistent visual 3D elevation, valid cache reuse; missing/no-data/403 remain fail-closed. No new trusted DEM validation or flight release is claimed; original safeguards and horizontal geometry are unchanged.
