#pragma once
#include "maptiler_buildings_decoder.hpp"
#include <functional>

namespace bluesky::planning {

// A visual overlay only. Never contributes to Route, terrain validation or release.
struct SilTransitInput {
    GeoPoint pad, first, last;
    double first_elevation_m{}, last_elevation_m{}; // same visual DEM datum
    double clearance_m{}, max_agl_m{}, speed_mps{};
    double climb_mps{}, descent_mps{}, acceleration_mps2{};
};

struct TransitBox { double south, west, north, east; };
struct TransitGround { double low, high; };
// For a point return the bilinear sample. For a box bound all contributing cells.
using TransitDem = std::function<std::optional<TransitGround>(TransitBox)>;

struct TransitPoint {
    GeoPoint point;
    double ground_m, elevation_m, distance_m, elapsed_s;
};
struct TransitLeg {
    std::vector<TransitPoint> points;
    double transition_agl_m{};
    bool raised_for_buildings{};
};
struct SilTransitPlan {
    TransitLeg departure, recovery;
    std::string error;
};
struct TransitCoverage {
    std::vector<BuildingTile> tiles;
    TransitBox dem_bounds{};
};
struct TransitTile {
    BuildingTile tile;
    BuildingTileResult data;
};

TransitCoverage transitCoverage(const SilTransitInput &input);
SilTransitPlan planSilTransit(const SilTransitInput &input, const TransitDem &dem,
                              const std::vector<TransitTile> &tiles);

} // namespace bluesky::planning
