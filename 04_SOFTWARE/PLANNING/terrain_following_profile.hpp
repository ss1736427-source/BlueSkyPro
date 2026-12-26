#pragma once

#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>
#include <utility>

namespace bluesky::planning {

// Sampled terrain-following design model, not terrain qualification or flight
// release. The shape-preserving C1 cubic is an interpolation of the available
// samples; unsampled terrain and obstacles are NOT proven clear.
struct TerrainFollowingNode {
    double distance_m;
    double ground_m;
};

struct TerrainFollowingLimits {
    double target_agl_m;
    double minimum_agl_m;
    double maximum_agl_m;
    double minimum_clearance_m;
    double minimum_speed_mps;
    double maximum_speed_mps;
    double maximum_climb_mps;
    double maximum_descent_mps;
    double maximum_vertical_acceleration_mps2;
    double maximum_duration_s;
};

enum class TerrainFollowingStatus { InvalidInput, AltitudeConflict, SpeedConflict, DurationConflict, Candidate };

struct TerrainFollowingPlan {
    TerrainFollowingStatus status{TerrainFollowingStatus::InvalidInput};
    double speed_mps{0.0};
    double duration_s{0.0};
    // Elevation and derivative d(elevation)/d(distance) for Hermite segments.
    std::vector<double> elevation_m;
    std::vector<double> slope;
};

inline TerrainFollowingPlan planTerrainFollowing(
    const std::vector<TerrainFollowingNode>& nodes, const TerrainFollowingLimits& limit)
{
    TerrainFollowingPlan result;
    const auto positive = [](double x) { return std::isfinite(x) && x > 0.0; };
    if (nodes.size() < 2 || !positive(limit.target_agl_m)
        || !std::isfinite(limit.minimum_agl_m) || limit.minimum_agl_m < 0.0
        || !positive(limit.maximum_agl_m) || limit.maximum_agl_m < limit.minimum_agl_m
        || !std::isfinite(limit.minimum_clearance_m) || limit.minimum_clearance_m < 0.0
        || !positive(limit.minimum_speed_mps) || !positive(limit.maximum_speed_mps)
        || limit.minimum_speed_mps > limit.maximum_speed_mps
        || !positive(limit.maximum_climb_mps) || !positive(limit.maximum_descent_mps)
        || !positive(limit.maximum_vertical_acceleration_mps2)
        || !positive(limit.maximum_duration_s))
        return result;
    if (limit.target_agl_m < std::max(limit.minimum_agl_m, limit.minimum_clearance_m)
        || limit.target_agl_m > limit.maximum_agl_m) {
        result.status = TerrainFollowingStatus::AltitudeConflict;
        return result;
    }
    const auto n = nodes.size();
    std::vector<double> h(n-1), secant(n-1), slope(n, 0.0), elevation(n);
    for (std::size_t i = 0; i < n; ++i) {
        if (!std::isfinite(nodes[i].distance_m) || !std::isfinite(nodes[i].ground_m))
            return result;
        elevation[i] = nodes[i].ground_m + limit.target_agl_m;
        if (!std::isfinite(elevation[i]))
            return result;
        if (i == 0) continue;
        h[i-1] = nodes[i].distance_m - nodes[i-1].distance_m;
        if (!positive(h[i-1]))
            return result;
        secant[i-1] = (elevation[i] - elevation[i-1])/h[i-1];
        if (!std::isfinite(secant[i-1]))
            return result;
    }
    // Monotone cubic Hermite interpolation: zero endpoint slopes, harmonic
    // mean at interior samples of same trend. No overshoot at a terrain crest.
    for (std::size_t i = 1; i+1 < n; ++i) {
        const double a = secant[i-1], b = secant[i];
        if ((a > 0.0 && b > 0.0) || (a < 0.0 && b < 0.0)) {
            const double w1 = 2*h[i] + h[i-1], w2 = h[i] + 2*h[i-1];
            slope[i] = (w1+w2)/(w1/a+w2/b);
            if (!std::isfinite(slope[i])) return result;
        }
    }

    // One global no-wind scenario speed, reduced BEFORE entering any steep
    // slope. Analytic derivative extrema of every cubic bound both vertical
    // rates and vertical acceleration (v_z = y' v, a_z = y'' v^2).
    double speed = limit.maximum_speed_mps;
    for (std::size_t i = 0; i+1 < n; ++i) {
        const double d = secant[i], m0 = slope[i], m1 = slope[i+1];
        const double A = 3*m0 + 3*m1 - 6*d;
        const double B = 6*d - 4*m0 - 2*m1;
        if (!std::isfinite(A) || !std::isfinite(B)) return result;
        double maxSlope = std::max(m0,m1), minSlope = std::min(m0,m1);
        if (A != 0.0) {
            const double t = -B/(2*A);
            if (t > 0.0 && t < 1.0) {
                const double extremum = (A*t+B)*t+m0;
                maxSlope = std::max(maxSlope, extremum);
                minSlope = std::min(minSlope, extremum);
            }
        }
        const double acceleration = std::max(std::abs(B), std::abs(2*A+B))/h[i];
        if (!std::isfinite(acceleration)) return result;
        if (maxSlope > 0.0) speed = std::min(speed, limit.maximum_climb_mps/maxSlope);
        if (minSlope < 0.0) speed = std::min(speed, limit.maximum_descent_mps/-minSlope);
        if (acceleration > 0.0)
            speed = std::min(speed, std::sqrt(limit.maximum_vertical_acceleration_mps2/acceleration));
    }
    if (!positive(speed) || speed < limit.minimum_speed_mps) {
        result.status = TerrainFollowingStatus::SpeedConflict;
        return result;
    }
    const double duration = (nodes.back().distance_m-nodes.front().distance_m)/speed;
    if (!positive(duration) || duration > limit.maximum_duration_s) {
        result.status = TerrainFollowingStatus::DurationConflict;
        return result;
    }
    result.status = TerrainFollowingStatus::Candidate;
    result.speed_mps = speed;
    result.duration_s = duration;
    result.elevation_m = std::move(elevation);
    result.slope = std::move(slope);
    return result;
}

} // namespace bluesky::planning
