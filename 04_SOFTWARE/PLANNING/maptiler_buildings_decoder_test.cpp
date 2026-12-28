#include "maptiler_buildings_decoder.hpp"

#include <cassert>
#include <cmath>
#include <cstdint>
#include <iostream>
#include <string>

using namespace bluesky::planning;

namespace {
void var(std::string& out, std::uint64_t v) {
    while (v >= 128) { out += static_cast<char>((v & 127u) | 128u); v >>= 7; }
    out += static_cast<char>(v);
}
void integer(std::string& out, unsigned field, std::uint64_t value) {
    var(out, field*8); var(out, value);
}
void data(std::string& out, unsigned field, const std::string& value) {
    var(out, field*8+2); var(out, value.size()); out += value;
}
std::string packed(std::initializer_list<std::uint32_t> ints) {
    std::string out; for (auto i : ints) var(out, i); return out;
}
std::string geometry() {
    // Clockwise exterior, counterclockwise hole, second exterior.
    // Cursor remains at previous final LineTo vertex across ClosePath.
    return packed({9, 0, 0, 26, 200, 0, 0, 200, 199, 0, 15,
                   9, 40, 159, 26, 0, 120, 120, 0, 0, 119, 15,
                   9, 240, 0, 26, 20, 0, 0, 20, 19, 0, 15});
}
std::string candidate(bool heights, std::string geom = geometry(),
                      std::uint64_t id = 7261768258ULL) {
    std::string out;
    integer(out, 1, id);
    if (heights) data(out, 2, packed({0,0,1,1}));
    integer(out, 3, 3);
    data(out,4,geom);
    return out;
}
std::string tile(const std::string& name, const std::string& feature,
                 unsigned top = 5, unsigned base = 0) {
    std::string layer, v;
    data(layer, 1, name);
    if (!feature.empty()) data(layer, 2, feature);
    data(layer, 3, "height");
    data(layer, 3, "height_min");
    integer(v, 5, top); data(layer, 4, v);
    v.clear(); integer(v, 5, base); data(layer, 4, v);
    integer(layer, 5, 4096);
    integer(layer, 15, 2);
    std::string out; data(out, 3, layer); return out;
}
}

int main() {
    const BuildingTile key{15,17103,11578}; // test tile from Lauterbrunnen probe
    const auto encoded = tile("building", candidate(true));
    const auto result = MapTilerBuildingsDecoder::decode(key, encoded);
    assert(result.decoded && result.building_layer_present && result.error.empty());
    assert(result.fragments.size() == 1);
    const auto& f = result.fragments.front();
    assert(f.source_id == 7261768258ULL);
    assert(f.height_m == 5.0 && f.height_min_m == 0.0);
    assert(f.polygons.size() == 2);
    assert(f.polygons[0].rings.size() == 2);
    const auto& ring = f.polygons[0].rings[0];
    assert(ring.size() == 5);
    assert(ring.front().latitude_deg == ring.back().latitude_deg);
    assert(ring.front().longitude_deg == ring.back().longitude_deg);
    assert(std::abs(ring.front().longitude_deg - (17103*360.0/32768-180)) < 1e-10);
    assert(ring[1].longitude_deg > ring[0].longitude_deg);
    assert(ring[2].latitude_deg < ring[1].latitude_deg);
    assert(ring.front().latitude_deg > 46 && ring.front().latitude_deg < 47);

    // Unknown and inconsistent heights are never normalized to zero.
    const auto missing = MapTilerBuildingsDecoder::decode(key, tile("building", candidate(false)));
    assert(missing.decoded && !missing.fragments.front().height_m &&
           !missing.fragments.front().height_min_m);
    const auto inconsistent = MapTilerBuildingsDecoder::decode(key, tile("building", candidate(true), 5, 5));
    assert(inconsistent.decoded && !inconsistent.fragments.front().height_m &&
           !inconsistent.fragments.front().height_min_m);

    // Labels are ignored; missing layer is explicitly different from a layer.
    const auto labels = MapTilerBuildingsDecoder::decode(key, tile("building_label", candidate(true)));
    assert(labels.decoded && !labels.building_layer_present && labels.fragments.empty());
    const auto empty = MapTilerBuildingsDecoder::decode(key, tile("building", ""));
    assert(empty.decoded && empty.building_layer_present && empty.fragments.empty());

    // Fail closed, never return a partially decoded tile on a structural error.
    assert(!MapTilerBuildingsDecoder::decode(key, "").decoded);
    assert(!MapTilerBuildingsDecoder::decode(key, encoded.substr(0, encoded.size()-1)).decoded);
    assert(!MapTilerBuildingsDecoder::decode(key, encoded + encoded).decoded);
    assert(!MapTilerBuildingsDecoder::decode(key, tile("building", candidate(true, packed({9,0,0,18,20,0,0,20})))).decoded);
    assert(!MapTilerBuildingsDecoder::decode({13,0,0}, encoded).decoded);
    assert(!MapTilerBuildingsDecoder::decode({15,32768,0}, encoded).decoded);
    assert(!MapTilerBuildingsDecoder::decode(key, std::string(16*1024*1024+1, 'a')).decoded);
    std::cout << "MapTiler Buildings decoder contract PASS (synthetic MVT only)\n";
}
