#include "maptiler_buildings_decoder.hpp"

#include <bit>
#include <cmath>
#include <limits>
#include <numbers>
#include <stdexcept>
#include <utility>

namespace bluesky::planning {
namespace {
constexpr std::size_t maxBytes = 16u * 1024u * 1024u;
constexpr std::size_t maxFeatures = 100000;
constexpr std::size_t maxGeometryWords = 200000;

[[noreturn]] void fail(const char* message) { throw std::runtime_error(message); }
void require(bool condition, const char* message) { if (!condition) fail(message); }

// Minimal bounded protobuf reader for MVT 2.x. All unknown fields are skipped,
// not interpreted as known fields. No untrusted strings enter error messages.
struct Reader {
    std::string_view bytes;
    std::uint64_t var() {
        std::uint64_t out = 0;
        for (unsigned shift = 0; shift <= 63; shift += 7) {
            require(!bytes.empty(), "MVT_TRUNCATED_VARINT");
            const auto byte = static_cast<unsigned char>(bytes.front());
            bytes.remove_prefix(1);
            require(shift != 63 || byte <= 1, "MVT_VARINT_OVERFLOW");
            out |= std::uint64_t(byte & 127u) << shift;
            if (!(byte & 128u)) return out;
        }
        fail("MVT_VARINT_OVERFLOW");
    }
    std::string_view take(std::uint64_t n) {
        require(n <= bytes.size(), "MVT_TRUNCATED_FIELD");
        const auto out = bytes.substr(0, static_cast<std::size_t>(n));
        bytes.remove_prefix(static_cast<std::size_t>(n));
        return out;
    }
    std::string_view data() { return take(var()); }
    std::pair<unsigned, unsigned> tag() {
        const auto v = var();
        require(v >= 8 && (v >> 3) <= 0x1fffffffu, "MVT_INVALID_TAG");
        return {static_cast<unsigned>(v >> 3), static_cast<unsigned>(v & 7)};
    }
    std::uint64_t fixed(unsigned n) {
        std::uint64_t v = 0;
        const auto b = take(n);
        for (unsigned i = 0; i < n; ++i)
            v |= std::uint64_t(static_cast<unsigned char>(b[i])) << (8 * i);
        return v;
    }
    void skip(unsigned wire) {
        switch (wire) {
        case 0: (void)var(); break;
        case 1: (void)take(8); break;
        case 2: (void)data(); break;
        case 5: (void)take(4); break;
        default: fail("MVT_UNSUPPORTED_WIRE_TYPE");
        }
    }
};
void wireIs(unsigned actual, unsigned expected) {
    require(actual == expected, "MVT_WRONG_WIRE_TYPE");
}
std::int64_t unzigzag(std::uint64_t v) {
    return static_cast<std::int64_t>(v >> 1) ^ -static_cast<std::int64_t>(v & 1);
}

std::optional<double> number(std::string_view bytes) {
    Reader r{bytes};
    std::optional<double> out;
    bool seen = false;
    while (!r.bytes.empty()) {
        const auto [f, w] = r.tag();
        if (f >= 1 && f <= 7) {
            require(!seen, "MVT_AMBIGUOUS_VALUE");
            seen = true;
        }
        switch (f) {
        case 2: wireIs(w, 5); out = std::bit_cast<float>(static_cast<std::uint32_t>(r.fixed(4))); break;
        case 3: wireIs(w, 1); out = std::bit_cast<double>(r.fixed(8)); break;
        case 4: wireIs(w, 0); out = static_cast<double>(std::bit_cast<std::int64_t>(r.var())); break;
        case 5: wireIs(w, 0); out = static_cast<double>(r.var()); break;
        case 6: wireIs(w, 0); out = static_cast<double>(unzigzag(r.var())); break;
        default: r.skip(w); break; // no implicit string/bool conversion
        }
    }
    if (out && !std::isfinite(*out)) out.reset();
    return out;
}

void words(Reader& source, unsigned wire, std::vector<std::uint32_t>& out) {
    auto append = [&](std::uint64_t n) {
        require(n <= std::numeric_limits<std::uint32_t>::max() &&
                out.size() < maxGeometryWords, "MVT_WORD_LIMIT");
        out.push_back(static_cast<std::uint32_t>(n));
    };
    if (wire == 0) append(source.var());
    else {
        wireIs(wire, 2);
        Reader packed{source.data()};
        while (!packed.bytes.empty()) append(packed.var());
    }
}

using TilePoint = std::pair<std::int64_t, std::int64_t>;

GeoPoint geographic(BuildingTile t, unsigned extent, TilePoint p) {
    const double scale = static_cast<double>(1u << t.zoom);
    const double x = (t.x + double(p.first) / extent) / scale;
    const double y = (t.y + double(p.second) / extent) / scale;
    return {std::atan(std::sinh(std::numbers::pi * (1 - 2*y))) *
            180 / std::numbers::pi, x * 360 - 180};
}

std::vector<BuildingPolygon> polygons(BuildingTile tile, unsigned extent,
                                      const std::vector<std::uint32_t>& g) {
    std::vector<BuildingPolygon> result;
    std::size_t i = 0;
    TilePoint cursor{};
    const auto coord = [&]() {
        require(g.size() - i >= 2, "MVT_GEOMETRY_TRUNCATED");
        const auto dx = unzigzag(g[i++]);
        const auto dy = unzigzag(g[i++]);
        cursor.first += dx;
        cursor.second += dy;
        // MVT permits coordinates outside the tile for clipping buffers.
        // Bound extreme values before conversion; normal buffer coordinates fit.
        const auto limit = 16 * static_cast<std::int64_t>(extent);
        require(std::abs(cursor.first) <= limit && std::abs(cursor.second) <= limit,
                "MVT_COORDINATE_RANGE");
        return cursor;
    };
    while (i < g.size()) {
        require(g[i++] == 9, "MVT_POLYGON_MOVETO_REQUIRED");
        std::vector<TilePoint> ring{coord()};
        require(i < g.size(), "MVT_GEOMETRY_TRUNCATED");
        const auto line = g[i++];
        const auto count = line >> 3;
        require((line & 7u) == 2 && count >= 2 && count <= (g.size()-i)/2,
                "MVT_POLYGON_LINETO_INVALID");
        for (unsigned j = 0; j < count; ++j) {
            auto p = coord();
            require(p != ring.back(), "MVT_ZERO_LENGTH_EDGE");
            ring.push_back(p);
        }
        require(i < g.size() && g[i++] == 15, "MVT_POLYGON_CLOSE_REQUIRED");
        require(ring.front() != ring.back(), "MVT_DUPLICATE_CLOSE");
        // Signed area in tile coordinates (Y down): positive exterior.
        long double area = 0;
        for (std::size_t j = 0; j < ring.size(); ++j) {
            const auto a = ring[j], b = ring[(j+1)%ring.size()];
            area += static_cast<long double>(a.first)*b.second -
                    static_cast<long double>(b.first)*a.second;
        }
        require(area != 0, "MVT_DEGENERATE_RING");
        std::vector<GeoPoint> geographicRing;
        geographicRing.reserve(ring.size()+1);
        for (auto p : ring) geographicRing.push_back(geographic(tile, extent, p));
        geographicRing.push_back(geographicRing.front());
        if (area > 0) result.push_back({});
        require(!result.empty(), "MVT_HOLE_BEFORE_EXTERIOR");
        result.back().rings.push_back(std::move(geographicRing));
    }
    require(!result.empty(), "MVT_NO_POLYGON");
    return result;
}

BuildingFragment feature(BuildingTile tile, unsigned extent, std::string_view bytes,
                         const std::vector<std::string_view>& keys,
                         const std::vector<std::optional<double>>& values) {
    Reader r{bytes};
    BuildingFragment out;
    out.tile = tile;
    std::uint64_t type = 0;
    std::vector<std::uint32_t> tags, geom;
    bool typeSeen = false;
    while (!r.bytes.empty()) {
        const auto [f, w] = r.tag();
        switch (f) {
        case 1: wireIs(w, 0); require(!out.source_id, "MVT_DUPLICATE_ID"); out.source_id = r.var(); break;
        case 2: words(r, w, tags); break;
        case 3: wireIs(w, 0); require(!typeSeen, "MVT_DUPLICATE_GEOMETRY_TYPE"); typeSeen = true; type = r.var(); break;
        case 4: words(r, w, geom); break;
        default: r.skip(w); break;
        }
    }
    require(type == 3, "MVT_BUILDING_NOT_POLYGON");
    require(tags.size()%2 == 0, "MVT_ODD_TAGS");
    bool seenTop = false, seenBase = false;
    for (std::size_t j = 0; j < tags.size(); j += 2) {
        require(tags[j] < keys.size() && tags[j+1] < values.size(), "MVT_TAG_INDEX_RANGE");
        const auto k = keys[tags[j]];
        const auto v = values[tags[j+1]];
        if (k == "height") {
            require(!seenTop, "MVT_DUPLICATE_HEIGHT");
            seenTop = true;
            if (v && *v > 0) out.height_m = v;
        } else if (k == "height_min") {
            require(!seenBase, "MVT_DUPLICATE_HEIGHT_MIN");
            seenBase = true;
            if (v && *v >= 0) out.height_min_m = v;
        }
    }
    if (out.height_m && out.height_min_m && *out.height_min_m >= *out.height_m) {
        out.height_m.reset();
        out.height_min_m.reset();
    }
    out.polygons = polygons(tile, extent, geom);
    return out;
}

void layer(BuildingTile tile, std::string_view bytes, BuildingTileResult& result) {
    Reader r{bytes};
    std::string_view name;
    std::uint64_t extent = 4096, version = 0;
    std::vector<std::string_view> keys, valuesRaw, features;
    while (!r.bytes.empty()) {
        const auto [f,w] = r.tag();
        switch (f) {
        case 1: wireIs(w,2); name = r.data(); break;
        case 2: wireIs(w,2); require(features.size()<maxFeatures, "MVT_FEATURE_LIMIT"); features.push_back(r.data()); break;
        case 3: wireIs(w,2); require(keys.size()<maxFeatures, "MVT_KEY_LIMIT"); keys.push_back(r.data()); break;
        case 4: wireIs(w,2); require(valuesRaw.size()<maxFeatures, "MVT_VALUE_LIMIT"); valuesRaw.push_back(r.data()); break;
        case 5: wireIs(w,0); extent = r.var(); break;
        case 15: wireIs(w,0); version = r.var(); break;
        default: r.skip(w); break;
        }
    }
    require(!name.empty(), "MVT_LAYER_NAME_REQUIRED");
    if (name != "building") return;
    require(!result.building_layer_present, "MVT_DUPLICATE_BUILDING_LAYER");
    require(version == 2 && extent > 0 && extent <= 65536, "MVT_LAYER_CONTRACT");
    result.building_layer_present = true;
    std::vector<std::optional<double>> values;
    values.reserve(valuesRaw.size());
    for (const auto raw : valuesRaw) values.push_back(number(raw));
    result.fragments.reserve(features.size());
    for (const auto raw : features)
        result.fragments.push_back(feature(tile, unsigned(extent), raw, keys, values));
}
} // namespace

BuildingTileResult MapTilerBuildingsDecoder::decode(BuildingTile tile, std::string_view bytes) {
    BuildingTileResult result;
    try {
        require(tile.zoom == 14 || tile.zoom == 15, "BUILDING_TILE_ZOOM_INVALID");
        const int size = 1 << tile.zoom;
        require(tile.x >= 0 && tile.y >= 0 && tile.x < size && tile.y < size,
                "BUILDING_TILE_COORDINATE_INVALID");
        require(!bytes.empty() && bytes.size() <= maxBytes, "BUILDING_TILE_PAYLOAD_INVALID");
        Reader r{bytes};
        bool sawLayer = false;
        while (!r.bytes.empty()) {
            const auto [f,w] = r.tag();
            if (f == 3) {
                wireIs(w,2);
                sawLayer = true;
                layer(tile, r.data(), result);
            } else r.skip(w);
        }
        require(sawLayer, "MVT_NO_LAYER");
        result.decoded = true;
    } catch (const std::runtime_error& e) {
        result = {};
        result.error = e.what();
    }
    return result;
}

} // namespace bluesky::planning
