#pragma once

#include "model/route_model.hpp"

#include <cstdint>
#include <optional>
#include <string>
#include <string_view>
#include <vector>

namespace bluesky::planning {

struct BuildingTile {
    int zoom{15};
    int x{0};
    int y{0};
};

// Retain all rings and keep tile fragments separate. Ring 0 is the exterior;
// subsequent rings are holes. Topological validity is not attested by decoding.
struct BuildingPolygon {
    std::vector<std::vector<GeoPoint>> rings;
};

struct BuildingFragment {
    BuildingTile tile;
    std::optional<std::uint64_t> source_id;
    std::optional<double> height_m;
    std::optional<double> height_min_m;
    std::vector<BuildingPolygon> polygons;
};

struct BuildingTileResult {
    bool decoded{false};
    bool building_layer_present{false};
    std::vector<BuildingFragment> fragments;
    std::string error;
};

// MapTiler documents height/height_min as approximate. No decoded tile,
// including an empty one, is authoritative obstacle or flight-release evidence.
class MapTilerBuildingsDecoder {
public:
    // Uncompressed Mapbox Vector Tile bytes; caller owns transport/decompression.
    // Source IDs are documented at z14+, so only native z14 and z15 are accepted.
    static BuildingTileResult decode(BuildingTile tile, std::string_view bytes);
};

} // namespace bluesky::planning
