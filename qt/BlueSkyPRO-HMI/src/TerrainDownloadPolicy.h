#pragma once

// No URLs, credentials or response bodies in diagnostic codes.
struct TerrainDownloadFailure {
    const char *code;
    bool retryable;
};

constexpr TerrainDownloadFailure terrainDownloadFailure(
    int status, bool networkError, bool transient, bool timedOut,
    bool oversized, bool emptyPayload)
{
    if (oversized) return {"TERRAIN_TILE_PAYLOAD_TOO_LARGE", false};
    if (status == 401 || status == 403) return {"TERRAIN_TILE_AUTHORIZATION_FAILED", false};
    if (status == 404) return {"TERRAIN_TILE_NOT_FOUND", false};
    if (status == 429) return {"TERRAIN_TILE_RATE_LIMITED", true};
    if (status >= 500) return {"TERRAIN_TILE_PROVIDER_UNAVAILABLE", true};
    if (timedOut) return {"TERRAIN_TILE_TIMEOUT", true};
    if (networkError) return {"TERRAIN_TILE_NETWORK_FAILED", transient};
    if (status < 200 || status >= 300) return {"TERRAIN_TILE_HTTP_FAILED", false};
    if (emptyPayload) return {"TERRAIN_TILE_EMPTY", true};
    return {nullptr, false};
}
