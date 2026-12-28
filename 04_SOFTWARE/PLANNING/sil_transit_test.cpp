#include "sil_transit.hpp"
#include "vertical_launch_recovery.hpp"
#include <cassert>
#include <cmath>
#include <limits>

using namespace bluesky::planning;
int main() {
    SilTransitInput in{{46,8},{46,8.002},{46.002,8},160,170,20,150,5,3,2,1};
    TransitDem flat=[](TransitBox){return TransitGround{100,100};};
    std::vector<TransitTile> tiles;
    for (auto t:transitCoverage(in).tiles) tiles.push_back({t,{true,true,{},{}}});
    auto run=[&](){return planSilTransit(in,flat,tiles);};
    auto clear=run();
    assert(clear.error.empty() && clear.departure.transition_agl_m==60);
    assert(clear.recovery.transition_agl_m==70);
    assert(clear.departure.points[1].elapsed_s==23);
    assert(clear.recovery.points.back().elevation_m==100);
    auto add=[&](double lat,double lon,double h) {
        BuildingFragment f;
        f.tile=tiles.front().tile;
        f.height_m=h;
        f.polygons.push_back({{{{lat,lon},{lat+0.000001,lon},{lat,lon+0.000001},{lat,lon}}}});
        tiles.front().data.fragments.push_back(f);
    };
    add(46,8.00085,80);
    auto raised=run();
    assert(raised.error.empty() && raised.departure.raised_for_buildings);
    assert(raised.departure.transition_agl_m==100 && !raised.recovery.raised_for_buildings);
    auto &out=raised.departure.points;
    assert(out[0].distance_m==0 && out[1].distance_m==0 && out[1].elevation_m==200);
    assert(out[1].point.longitude_deg==in.pad.longitude_deg && out.back().elevation_m==160);
    assert(out.back().elapsed_s>clear.departure.points.back().elapsed_s);
    add(46.001,8,110);
    auto both=run();
    assert(both.error.empty() && both.recovery.transition_agl_m==130);
    assert(both.recovery.points.front().elevation_m==170 && both.recovery.points[1].elevation_m==230);
    assert(both.recovery.points.back().point.latitude_deg==46);
    auto &fragments=tiles.front().data.fragments;
    fragments.back().height_m=140;
    auto blocked=run();
    assert(blocked.error=="RETURN_AGL_LIMIT" && blocked.departure.points.empty());
    fragments.back().height_m.reset();
    assert(run().error=="RETURN_UNKNOWN_HEIGHT");
    fragments.clear();
    add(46,8,5);
    assert(run().error=="OUT_PAD_BLOCKED");
    fragments.clear();
    add(46,8.002,70);
    assert(run().error=="OUT_WAYPOINT_BLOCKED");
    fragments.clear();
    add(46.001,8.001,500);
    assert(run().error.empty());
    fragments.clear();
    TransitDem ridge=[](TransitBox b){return TransitGround{100,b.west<8.001 && b.east>8.001?190.:100.};};
    assert(planSilTransit(in,ridge,tiles).departure.transition_agl_m==110);
    assert(planSilTransit(in,[](TransitBox){return std::nullopt;},tiles).error=="OUT_DEM_GAP");
    tiles.front().data.building_layer_present=false;
    assert(run().error=="BUILDINGS_GAP");
    tiles.front().data.building_layer_present=true;
    auto saved=tiles.back(); tiles.pop_back();
    assert(run().error=="BUILDINGS_GAP");
    tiles.push_back(saved);
    in.speed_mps=std::numeric_limits<double>::quiet_NaN();
    assert(run().error=="INVALID_LIMIT");
    in.speed_mps=5;
    in.first=in.last=in.pad;
    tiles.clear();
    for (auto t:transitCoverage(in).tiles) tiles.push_back({t,{true,true,{},{}}});
    auto vertical=run();
    assert(vertical.error.empty() && vertical.departure.points.size()==2 && vertical.recovery.points.size()==2);
    assert(vertical.recovery.points.back().elapsed_s==37);
    VerticalLaunchRecoveryInput profile;
    profile.vehicle_max_altitude_m=200;
    profile.obstacles.push_back({"?",std::numeric_limits<double>::quiet_NaN()});
    assert(VerticalLaunchRecoveryPlanner::calculate(profile,"test").status==VerticalProfileStatus::Infeasible);
}
