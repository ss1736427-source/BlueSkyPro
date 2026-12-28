#include "../src/TerrainDownloadPolicy.h"
#include <cassert>
#include <string_view>

int main() {
    using Source = MapTilerCredentialSource;
    assert(selectMapTilerCredentialSource(true,true)==Source::Environment);
    assert(selectMapTilerCredentialSource(true,false)==Source::Environment);
    assert(selectMapTilerCredentialSource(false,true)==Source::Vault);
    assert(selectMapTilerCredentialSource(false,false)==Source::Missing);
    assert(std::string_view(mapTilerCredentialSourceLabel(Source::Environment))=="UNIFIED_ENV");
    assert(std::string_view(mapTilerCredentialSourceLabel(Source::Vault))=="UNIFIED_VAULT");
    assert(std::string_view(mapTilerCredentialSourceLabel(Source::Missing))=="MISSING");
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
