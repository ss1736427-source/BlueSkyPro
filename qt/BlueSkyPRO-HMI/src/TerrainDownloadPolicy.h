#pragma once

// Native DEM requests must be identifiable independently of browser map requests.
inline constexpr const char *terrainNativeUserAgent = "BlueSkyPRO-DEM/1.0";

enum class TerrainCredentialSource { DedicatedEnvironment, DedicatedVault, SharedMapKey, Missing };

constexpr TerrainCredentialSource selectTerrainCredentialSource(
    bool dedicatedEnvironment, bool dedicatedVault, bool sharedMapKey)
{
    if (dedicatedEnvironment) return TerrainCredentialSource::DedicatedEnvironment;
    if (dedicatedVault) return TerrainCredentialSource::DedicatedVault;
    if (sharedMapKey) return TerrainCredentialSource::SharedMapKey;
    return TerrainCredentialSource::Missing;
}

constexpr const char *terrainCredentialSourceLabel(TerrainCredentialSource source)
{
    switch (source) {
    case TerrainCredentialSource::DedicatedEnvironment: return "DEDICATED_ENV";
    case TerrainCredentialSource::DedicatedVault: return "DEDICATED_VAULT";
    case TerrainCredentialSource::SharedMapKey: return "SHARED_MAP";
    case TerrainCredentialSource::Missing: return "MISSING";
    }
    return "MISSING";
}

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
