#include "../src/TerrainDownloadPolicy.h"
#include <cassert>
#include <string_view>

int main() {
    using Source = TerrainCredentialSource;
    assert(selectTerrainCredentialSource(true,true,true)==Source::DedicatedEnvironment);
    assert(selectTerrainCredentialSource(true,false,false)==Source::DedicatedEnvironment);
    assert(selectTerrainCredentialSource(false,true,true)==Source::DedicatedVault);
    assert(selectTerrainCredentialSource(false,true,false)==Source::DedicatedVault);
    assert(selectTerrainCredentialSource(false,false,true)==Source::SharedMapKey);
    assert(selectTerrainCredentialSource(false,false,false)==Source::Missing);
    assert(std::string_view(terrainCredentialSourceLabel(Source::DedicatedEnvironment))=="DEDICATED_ENV");
    assert(std::string_view(terrainCredentialSourceLabel(Source::DedicatedVault))=="DEDICATED_VAULT");
    assert(std::string_view(terrainCredentialSourceLabel(Source::SharedMapKey))=="SHARED_MAP");
    assert(std::string_view(terrainCredentialSourceLabel(Source::Missing))=="MISSING");
    assert(std::string_view(terrainNativeUserAgent)=="BlueSkyPRO-DEM/1.0");
    auto check=[](int status,bool error,bool transient,bool timedOut,bool oversized,bool empty,
                  const char* expected,bool retry) {
        auto result=terrainDownloadFailure(status,error,transient,timedOut,oversized,empty);
        assert(result.retryable==retry);
        if(expected) assert(result.code && std::string_view(result.code)==expected);
        else assert(!result.code);
    };
    check(200,false,false,false,false,false,nullptr,false);
    check(401,true,false,false,false,true,"TERRAIN_TILE_AUTHORIZATION_FAILED",false);
    check(403,true,false,false,false,true,"TERRAIN_TILE_AUTHORIZATION_FAILED",false);
    check(404,true,false,false,false,true,"TERRAIN_TILE_NOT_FOUND",false);
    check(429,true,false,false,false,true,"TERRAIN_TILE_RATE_LIMITED",true);
    check(503,true,false,false,false,true,"TERRAIN_TILE_PROVIDER_UNAVAILABLE",true);
    check(0,true,true,true,false,true,"TERRAIN_TILE_TIMEOUT",true);
    check(0,true,false,false,false,true,"TERRAIN_TILE_NETWORK_FAILED",false);
    check(200,false,false,false,true,false,"TERRAIN_TILE_PAYLOAD_TOO_LARGE",false);
    check(200,false,false,false,false,true,"TERRAIN_TILE_EMPTY",true);
}
