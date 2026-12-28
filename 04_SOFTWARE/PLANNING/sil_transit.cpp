#include "sil_transit.hpp"
#include "vertical_launch_recovery.hpp"
#include <algorithm>
#include <cmath>
#include <numbers>

namespace bluesky::planning {
namespace {
constexpr double rad = std::numbers::pi / 180;
constexpr double lateral = 5.0; // SIL screening assumption only, not a certified clearance
constexpr double metres = 110000.0; // conservative padding in degrees
constexpr int zoom = 15;
bool valid(GeoPoint p) {
    return std::abs(p.latitude_deg) < 85 && std::abs(p.longitude_deg) < 180;
}
TransitBox bounds(GeoPoint a, GeoPoint b, double margin) {
    double dy = margin / metres;
    double lat = std::max(std::abs(a.latitude_deg),std::abs(b.latitude_deg)) + dy;
    double dx = dy / std::cos(lat*rad);
    return {std::min(a.latitude_deg,b.latitude_deg)-dy, std::min(a.longitude_deg,b.longitude_deg)-dx,
            std::max(a.latitude_deg,b.latitude_deg)+dy, std::max(a.longitude_deg,b.longitude_deg)+dx};
}
bool overlaps(TransitBox a, TransitBox b) {
    return a.south<=b.north && a.north>=b.south && a.west<=b.east && a.east>=b.west;
}
double length(GeoPoint a, GeoPoint b) {
    return std::hypot((a.longitude_deg-b.longitude_deg)*std::cos((a.latitude_deg+b.latitude_deg)*rad/2),
                      a.latitude_deg-b.latitude_deg)*rad*6371000;
}
bool same(BuildingTile a, BuildingTile b) {
    return a.zoom==b.zoom && a.x==b.x && a.y==b.y;
}
bool known(const std::optional<TransitGround> &g) {
    return g && std::isfinite(g->low) && std::isfinite(g->high) && g->low<=g->high;
}
double verticalTime(double dz, const SilTransitInput &in) {
    const double speed = dz>=0 ? in.climb_mps : in.descent_mps;
    const double distance = std::abs(dz);
    const double accel = in.acceleration_mps2;
    return distance<=speed*speed/accel ? 2*std::sqrt(distance/accel) : distance/speed+speed/accel;
}

std::string buildLeg(const SilTransitInput &in, bool returning, const TransitDem &dem,
                     const std::vector<TransitTile> &tiles, TransitLeg &out) {
    const GeoPoint wp=returning ? in.last : in.first;
    const double end=returning ? in.last_elevation_m : in.first_elevation_m;
    const double distance=length(in.pad,wp);
    const int n=std::max(1,static_cast<int>(std::ceil(distance/15.0)));
    std::vector<TransitBox> corridor;
    double lowest=1e9, highest=-1e9;
    for (int i=0; i<=n; ++i) {
        double t=double(i)/n;
        GeoPoint p={std::lerp(in.pad.latitude_deg,wp.latitude_deg,t),
                    std::lerp(in.pad.longitude_deg,wp.longitude_deg,t)};
        const auto g=dem(bounds(p,p,0));
        if (!known(g) || g->low!=g->high) return "DEM_GAP";
        if (i) {
            corridor.push_back(bounds(out.points.back().point,p,lateral));
            const auto range=dem(corridor.back());
            if (!known(range)) return "DEM_GAP";
            highest=std::max(highest,range->high);
            lowest=std::min(lowest,range->low);
        }
        highest=std::max(highest,g->high);
        lowest=std::min(lowest,g->low);
        out.points.push_back({p,g->low,0,distance*t,0});
    }
    const double base=out.points.front().ground_m;
    const double wpGround=out.points.back().ground_m;
    if (end-wpGround<in.clearance_m-1e-6 || end-wpGround>in.max_agl_m+1e-6)
        return "WAYPOINT_LIMIT";
    VerticalLaunchRecoveryInput profile;
    profile.point=in.pad;
    profile.terrain_elevation_m=base;
    profile.minimum_clearance_m=in.clearance_m;
    profile.regulatory_minimum_altitude_m=highest+in.clearance_m;
    profile.vehicle_minimum_transition_altitude_m=end;
    profile.vehicle_max_altitude_m=lowest+in.max_agl_m;
    const auto envelope=bounds(in.pad,wp,lateral);
    const auto column=bounds(in.pad,in.pad,lateral);
    for (const auto &tile:tiles) for (const auto &f:tile.data.fragments) {
        if (!same(f.tile,tile.tile) || f.polygons.empty()) return "INVALID_FOOTPRINT";
        for (const auto &polygon:f.polygons) {
            if (polygon.rings.empty() || polygon.rings.front().size()<3) return "INVALID_FOOTPRINT";
            // Deliberately include holes and the whole fragment box. A narrow
            // obstacle between two samples must intersect at least one box.
            TransitBox b{90,180,-90,-180};
            for (GeoPoint p:polygon.rings.front()) {
                if (!valid(p)) return "INVALID_FOOTPRINT";
                b.south=std::min(b.south,p.latitude_deg); b.north=std::max(b.north,p.latitude_deg);
                b.west=std::min(b.west,p.longitude_deg); b.east=std::max(b.east,p.longitude_deg);
            }
            if (!overlaps(b,envelope)) continue;
            if (overlaps(b,column)) return "PAD_BLOCKED";
            if (std::none_of(corridor.begin(),corridor.end(),[&](auto box){return overlaps(b,box);})) continue;
            if (!f.height_m || !std::isfinite(*f.height_m) || *f.height_m<=0
                || (f.height_min_m && (!std::isfinite(*f.height_min_m) || *f.height_min_m>*f.height_m)))
                return "UNKNOWN_HEIGHT";
            auto ground=dem(b);
            if (!known(ground)) return "DEM_FOOTPRINT_GAP";
            const double roof=ground->high+*f.height_m;
            if (overlaps(b,bounds(wp,wp,lateral)) && roof+in.clearance_m>end)
                return "WAYPOINT_BLOCKED";
            profile.obstacles.push_back({f.source_id ? std::to_string(*f.source_id) : "BUILDING", roof});
        }
    }
    const auto transition=VerticalLaunchRecoveryPlanner::calculate(profile,"MT01-SIL-TRANSIT-1");
    const double cruise=transition.safe_transition_altitude_m;
    if (transition.status!=VerticalProfileStatus::Valid || cruise>lowest+in.max_agl_m)
        return "AGL_LIMIT";
    out.raised_for_buildings=cruise>std::max(highest+in.clearance_m,end);
    out.transition_agl_m=cruise-base;
    for (auto &p:out.points) p.elevation_m=cruise;
    if (distance==0) {
        if (cruise>end+1e-6) return "WAYPOINT_BLOCKED";
        out.points.resize(1);
    }
    out.points.insert(out.points.begin(),TransitPoint{in.pad,base,base,0,0});
    if (cruise>end) out.points.push_back({wp,wpGround,end,distance,0});
    if (returning) {
        std::reverse(out.points.begin(),out.points.end());
        for (auto &p:out.points) p.distance_m=distance-p.distance_m;
    }
    for (size_t i=1;i<out.points.size();++i) {
        auto &p=out.points[i];
        const auto &prev=out.points[i-1];
        const double dx=p.distance_m-prev.distance_m;
        p.elapsed_s=prev.elapsed_s+(dx>0 ? dx/in.speed_mps : verticalTime(p.elevation_m-prev.elevation_m,in));
        if (!std::isfinite(p.elapsed_s) || p.elapsed_s<=prev.elapsed_s) return "TIMING_INVALID";
    }
    return {};
}
} // namespace

TransitCoverage transitCoverage(const SilTransitInput &in) {
    TransitCoverage c;
    if (!valid(in.pad) || !valid(in.first) || !valid(in.last)
        || length(in.pad,in.first)>10000 || length(in.pad,in.last)>10000) return {};
    c.dem_bounds=bounds(in.pad,in.pad,150);
    for (GeoPoint wp:{in.first,in.last}) {
        auto b=bounds(in.pad,wp,150);
        if (!valid({b.south,b.west}) || !valid({b.north,b.east})) return {};
        auto &d=c.dem_bounds;
        d={std::min(d.south,b.south),std::min(d.west,b.west),std::max(d.north,b.north),std::max(d.east,b.east)};
        auto x=[](double lon){return int((lon+180)/360*(1<<zoom));};
        auto y=[](double lat){return int((1-std::asinh(std::tan(lat*rad))/std::numbers::pi)*0.5*(1<<zoom));};
        b=bounds(in.pad,wp,lateral);
        for (int i=x(b.west);i<=x(b.east);++i) for (int j=y(b.north);j<=y(b.south);++j) {
            BuildingTile t{zoom,i,j};
            if (std::none_of(c.tiles.begin(),c.tiles.end(),[&](auto a){return same(a,t);})) c.tiles.push_back(t);
            if (c.tiles.size()>32) return {};
        }
    }
    return c;
}

SilTransitPlan planSilTransit(const SilTransitInput &in,const TransitDem &dem,
                              const std::vector<TransitTile> &tiles) {
    if (!dem || !std::isfinite(in.first_elevation_m) || !std::isfinite(in.last_elevation_m)
        || in.clearance_m>in.max_agl_m) return {{},{},"INVALID_INPUT"};
    for (double v:{in.clearance_m,in.max_agl_m,in.speed_mps,in.climb_mps,in.descent_mps,in.acceleration_mps2})
        if (!std::isfinite(v) || v<=0) return {{},{},"INVALID_LIMIT"};
    const auto c=transitCoverage(in);
    if (c.tiles.empty() || tiles.size()!=c.tiles.size()) return {{},{},"BUILDINGS_GAP"};
    for (auto t:c.tiles)
        if (std::none_of(tiles.begin(),tiles.end(),[&](const auto &r){
            return same(r.tile,t) && r.data.decoded && r.data.building_layer_present;
        })) return {{},{},"BUILDINGS_GAP"};
    SilTransitPlan plan;
    auto error=buildLeg(in,false,dem,tiles,plan.departure);
    if (!error.empty()) return {{},{},"OUT_"+error};
    error=buildLeg(in,true,dem,tiles,plan.recovery);
    if (!error.empty()) return {{},{},"RETURN_"+error};
    return plan;
}
} // namespace bluesky::planning
