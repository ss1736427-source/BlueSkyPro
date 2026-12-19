#include "weather_coverage_request.hpp"

#include <cassert>
#include <cmath>

using namespace bluesky::planning;
using namespace bluesky::weather;

namespace {
Mission fixtureMission()
{
    Mission mission;
    mission.identity.mission_id = "MISSION-WX-01";
    mission.identity.mission_version = "3";
    mission.selected_solution.calculation_input_version = "INPUT-7";
    mission.origin = MissionOrigin{37.60, 55.70, "EPSG:4326", "PLANNED_TAKEOFF", 5.0, 0.0};
    mission.geometry_objects.push_back({
        "AOI-01", "POLYGON_AOI", "EPSG:4326",
        {{37.60,55.70,std::nullopt,std::nullopt},
         {37.61,55.70,std::nullopt,std::nullopt},
         {37.61,55.71,std::nullopt,std::nullopt},
         {37.60,55.71,std::nullopt,std::nullopt}},
        {"TEMPLATE-SURVEY"}, 2});
    mission.geometry_objects.push_back({
        "TASK-OBS-01", "INSPECTION_POINTS", "EPSG:4326",
        {{37.605,55.705,std::nullopt,std::nullopt}},
        {"TEMPLATE-SURVEY"}, 1});
    return mission;
}

Route fixtureRoute()
{
    Route route;
    route.lineage.route_id = "ROUTE-01";
    route.lineage.route_version = "4";
    route.lineage.mission_id = "MISSION-WX-01";
    route.lineage.mission_version = "3";
    route.lineage.calculation_input_version = "INPUT-7";
    route.waypoints = {
        {"WP-1", {55.70, 37.60}, 50.0, true, AltitudeReference::AGL},
        {"WP-2", {55.72, 37.62}, 80.0, true, AltitudeReference::AGL}
    };
    return route;
}

WeatherCoverageRequestOptions fixtureOptions()
{
    WeatherCoverageRequestOptions options;
    options.spatial_buffer_m = 1000.0;
    options.time_window = {"2026-11-08T06:00:00Z", "2026-11-08T09:00:00Z"};
    options.required_area_altitudes_agl_m = {30.0, 50.0};
    return options;
}
}

int main()
{
    const auto mission = fixtureMission();
    const auto route = fixtureRoute();
    const auto options = fixtureOptions();

    const auto result = WeatherCoverageRequestBuilder::build(mission, route, options);
    assert(result.valid);
    assert(result.errors.empty());
    assert(result.request.mission_id == "MISSION-WX-01");
    assert(result.request.mission_version == "3");
    assert(result.request.route_id == "ROUTE-01");
    assert(result.request.route_version == "4");
    assert(result.request.components.size() == 4); // AOI + task points + route + planned origin
    assert(result.request.bounds.south_deg < 55.70);
    assert(result.request.bounds.north_deg > 55.72);
    assert(result.request.bounds.west_deg < 37.60);
    assert(result.request.bounds.east_deg > 37.62);
    assert(result.request.required_altitudes_agl_m.size() == 3);
    assert(result.request.required_altitudes_agl_m[0] == 30.0);
    assert(result.request.required_altitudes_agl_m[1] == 50.0);
    assert(result.request.required_altitudes_agl_m[2] == 80.0);
    assert(result.request.provider_levels_agl_m.size() == 3);
    assert(result.request.provider_levels_agl_m[0] == 30);
    assert(result.request.provider_levels_agl_m[1] == 50);
    assert(result.request.provider_levels_agl_m[2] == 80);

    auto secondRoute = route;
    secondRoute.lineage.route_id = "ROUTE-02";
    secondRoute.lineage.route_version = "1";
    secondRoute.waypoints = {
        {"WP-A", {55.75, 37.65}, 50.0, true, AltitudeReference::AGL},
        {"WP-B", {55.80, 37.70}, 100.0, true, AltitudeReference::AGL}
    };
    const auto multiRoute = WeatherCoverageRequestBuilder::build(
        mission, std::vector<Route>{route, secondRoute}, options);
    assert(multiRoute.valid);
    assert(multiRoute.request.route_id == "MULTI_CANDIDATE");
    assert(multiRoute.request.candidate_routes.size() == 2);
    assert(multiRoute.request.components.size() == 5);
    assert(multiRoute.request.bounds.north_deg > 55.80);
    assert(multiRoute.request.bounds.east_deg > 37.70);
    assert(multiRoute.request.required_altitudes_agl_m.size() == 4);
    assert(multiRoute.request.required_altitudes_agl_m.back() == 100.0);
    assert((multiRoute.request.provider_levels_agl_m
            == std::vector<int>{30, 50, 80, 100}));

    auto duplicateCandidate = WeatherCoverageRequestBuilder::build(
        mission, std::vector<Route>{route, route}, options);
    assert(!duplicateCandidate.valid);

    auto westernCandidate = route;
    westernCandidate.lineage.route_id = "ROUTE-WEST";
    westernCandidate.waypoints = {
        {"WP-W1", {55.70, 10.0}, 50.0, true, AltitudeReference::AGL},
        {"WP-W2", {55.72, 10.1}, 80.0, true, AltitudeReference::AGL}
    };
    auto easternCandidate = route;
    easternCandidate.lineage.route_id = "ROUTE-EAST";
    easternCandidate.waypoints = {
        {"WP-E1", {55.70, 66.0}, 50.0, true, AltitudeReference::AGL},
        {"WP-E2", {55.72, 66.1}, 80.0, true, AltitudeReference::AGL}
    };
    const auto oversizedUnion = WeatherCoverageRequestBuilder::build(
        mission, std::vector<Route>{westernCandidate, easternCandidate}, options);
    assert(!oversizedUnion.valid);

    auto mismatchedRoute = route;
    mismatchedRoute.lineage.mission_version = "2";
    const auto mismatch = WeatherCoverageRequestBuilder::build(
        mission, mismatchedRoute, options);
    assert(!mismatch.valid);
    assert(!mismatch.errors.empty());

    auto invalidTime = options;
    invalidTime.time_window.valid_from_utc = "2026-11-08T06:00:00+00:00";
    const auto timeFailure = WeatherCoverageRequestBuilder::build(
        mission, route, invalidTime);
    assert(!timeFailure.valid);

    auto impossibleDate = options;
    impossibleDate.time_window.valid_from_utc = "2026-02-30T06:00:00Z";
    const auto dateFailure = WeatherCoverageRequestBuilder::build(
        mission, route, impossibleDate);
    assert(!dateFailure.valid);

    auto invalidAltitudeRoute = route;
    invalidAltitudeRoute.waypoints.front().altitude_reference = AltitudeReference::AMSL;
    const auto altitudeFailure = WeatherCoverageRequestBuilder::build(
        mission, invalidAltitudeRoute, options);
    assert(!altitudeFailure.valid);

    auto invalidBuffer = options;
    invalidBuffer.spatial_buffer_m = 0.0;
    const auto bufferFailure = WeatherCoverageRequestBuilder::build(
        mission, route, invalidBuffer);
    assert(!bufferFailure.valid);

    auto missingAreaLevels = options;
    missingAreaLevels.required_area_altitudes_agl_m.clear();
    const auto areaLevelFailure = WeatherCoverageRequestBuilder::build(
        mission, route, missingAreaLevels);
    assert(!areaLevelFailure.valid);

    auto interpolatedOptions = options;
    interpolatedOptions.required_area_altitudes_agl_m = {65.0};
    const auto interpolated = WeatherCoverageRequestBuilder::build(
        mission, route, interpolatedOptions);
    assert(interpolated.valid);
    assert(interpolated.request.provider_levels_agl_m.size() == 2);
    assert(interpolated.request.provider_levels_agl_m[0] == 50);
    assert(interpolated.request.provider_levels_agl_m[1] == 80);

    auto lowAltitudeOptions = options;
    lowAltitudeOptions.required_area_altitudes_agl_m = {5.0};
    auto lowAltitudeRoute = route;
    lowAltitudeRoute.waypoints.front().altitude_m = 5.0;
    lowAltitudeRoute.waypoints.back().altitude_m = 5.0;
    const auto lowAltitude = WeatherCoverageRequestBuilder::build(
        mission, lowAltitudeRoute, lowAltitudeOptions);
    assert(!lowAltitude.valid); // No paired U/V at 2 m to bracket 5 m.
    lowAltitudeOptions.required_area_altitudes_agl_m = {15.0};
    lowAltitudeRoute.waypoints.front().altitude_m = 15.0;
    lowAltitudeRoute.waypoints.back().altitude_m = 15.0;
    const auto lowWind = WeatherCoverageRequestBuilder::build(
        mission, lowAltitudeRoute, lowAltitudeOptions);
    assert(lowWind.valid);
    assert((lowWind.request.provider_levels_agl_m == std::vector<int>{10, 20}));

    auto unsupportedAltitudeOptions = options;
    unsupportedAltitudeOptions.required_area_altitudes_agl_m = {200.0};
    const auto unsupportedAltitude = WeatherCoverageRequestBuilder::build(
        mission, route, unsupportedAltitudeOptions);
    assert(!unsupportedAltitude.valid);

    auto largeGapRoute = route;
    largeGapRoute.waypoints.front().altitude_m = 150.0;
    const auto largeGapFailure = WeatherCoverageRequestBuilder::build(
        mission, largeGapRoute, options);
    assert(!largeGapFailure.valid);

    auto datelineRoute = route;
    datelineRoute.waypoints.front().position.longitude_deg = 179.9;
    datelineRoute.waypoints.back().position.longitude_deg = -179.9;
    const auto datelineFailure = WeatherCoverageRequestBuilder::build(
        mission, datelineRoute, options);
    assert(!datelineFailure.valid);

    auto oversizedMission = mission;
    oversizedMission.geometry_objects.front().coordinates = {
        {0.0, 0.0, std::nullopt, std::nullopt},
        {31.0, 0.0, std::nullopt, std::nullopt},
        {31.0, 1.0, std::nullopt, std::nullopt}
    };
    const auto oversizedFailure = WeatherCoverageRequestBuilder::build(
        oversizedMission, route, options);
    assert(!oversizedFailure.valid);

    return 0;
}
