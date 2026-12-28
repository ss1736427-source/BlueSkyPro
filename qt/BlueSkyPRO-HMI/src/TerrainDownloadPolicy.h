#pragma once

// Native DEM requests must be identifiable independently of browser map requests.
inline constexpr const char *terrainNativeUserAgent = "BlueSkyPRO-DEM/1.0";

// One credential for all MapTiler requests; keep client UA identification distinct.
enum class MapTilerCredentialSource { Environment, Vault, Missing };

constexpr MapTilerCredentialSource selectMapTilerCredentialSource(bool environment, bool vault)
{
    if (environment) return MapTilerCredentialSource::Environment;
    if (vault) return MapTilerCredentialSource::Vault;
    return MapTilerCredentialSource::Missing;
}

constexpr const char *mapTilerCredentialSourceLabel(MapTilerCredentialSource source)
{
    switch (source) {
    case MapTilerCredentialSource::Environment: return "UNIFIED_ENV";
    case MapTilerCredentialSource::Vault: return "UNIFIED_VAULT";
    case MapTilerCredentialSource::Missing: return "MISSING";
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
