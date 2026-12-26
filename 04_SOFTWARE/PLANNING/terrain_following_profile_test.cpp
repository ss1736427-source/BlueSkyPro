#include "terrain_following_profile.hpp"
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <cassert>
#include <cmath>

using namespace bluesky::planning;

int main()
{
    const TerrainFollowingLimits limits{50.0, 20.0, 120.0, 20.0, 1.0, 10.0, 3.0, 3.0, 1.0, 2700.0};
    const std::vector<TerrainFollowingNode> flat{{0,100},{15,100},{30,100}};
    auto p = planTerrainFollowing(flat, limits);
    assert(p.status == TerrainFollowingStatus::Candidate);
    assert(p.speed_mps == 10.0);
    assert(p.elevation_m.front() == 150.0 && p.elevation_m.back() == 150.0);

    // Interior ridge is above the original straight segment, but the
    // terrain-following profile keeps the target at every sample.
    const std::vector<TerrainFollowingNode> ridge{{0,100},{100,100},{200,180},{300,100},{400,100}};
    p = planTerrainFollowing(ridge, limits);
    assert(p.status == TerrainFollowingStatus::Candidate);
    assert(p.speed_mps < limits.maximum_speed_mps);
    assert(p.elevation_m[2] == 230.0);
    assert(p.elevation_m.front() == 150.0 && p.elevation_m.back() == 150.0);
    assert(p.slope.front() == 0.0 && p.slope[2] == 0.0 && p.slope.back() == 0.0);
    assert(std::abs(p.duration_s - 400.0 / p.speed_mps) < 1e-8);
    // Independently sample every cubic derivative and assert motion limits.
    for (std::size_t i = 0; i+1 < ridge.size(); ++i) {
        const double h = ridge[i+1].distance_m-ridge[i].distance_m;
        const double d = (p.elevation_m[i+1]-p.elevation_m[i])/h;
        const double m0 = p.slope[i], m1 = p.slope[i+1];
        for (int k = 0; k <= 100; ++k) {
            const double s = k/100.0;
            const double dy = 6*s*(1-s)*d + (3*s*s-4*s+1)*m0 + (3*s*s-2*s)*m1;
            const double ddy = (6*(1-2*s)*d + (6*s-4)*m0 + (6*s-2)*m1)/h;
            assert(dy*p.speed_mps <= limits.maximum_climb_mps+1e-8);
            assert(dy*p.speed_mps >= -limits.maximum_descent_mps-1e-8);
            assert(std::abs(ddy*p.speed_mps*p.speed_mps) <= limits.maximum_vertical_acceleration_mps2+1e-8);
        }
    }

    auto constrained = limits;
    constrained.maximum_duration_s = 1.0;
    assert(planTerrainFollowing(ridge, constrained).status == TerrainFollowingStatus::DurationConflict);
    constrained = limits;
    constrained.minimum_clearance_m = 51.0;
    assert(planTerrainFollowing(ridge, constrained).status == TerrainFollowingStatus::AltitudeConflict);
    assert(planTerrainFollowing({{0,100},{15,500},{30,100}}, limits).status == TerrainFollowingStatus::SpeedConflict);
    assert(planTerrainFollowing({{0,100},{0,100}}, limits).status == TerrainFollowingStatus::InvalidInput);
    assert(planTerrainFollowing({{0,100},{15,NAN}}, limits).status == TerrainFollowingStatus::InvalidInput);
    return 0;
}
