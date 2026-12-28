#include "TerrainRgbRouteSampler.h"

#include "MapTilerTerrainRgbDecoder.h"
#include "../../../04_SOFTWARE/PLANNING/terrain_following_profile.hpp"
#include <QJsonDocument>
#include <QJsonObject>

#include <QFile>
#include <QCryptographicHash>
#include <QStringList>
#include <QVariant>
#include <QtMath>

#include <algorithm>
#include <cmath>
#include <limits>
#include <QVector>

namespace
{
constexpr double kEarthRadiusM = 6371008.8;
constexpr double kMercatorLatitudeLimit = 85.0511287798066;
constexpr double kPi = 3.14159265358979323846;

void setError(QString *target, const QString &value)
{
    if (target)
        *target = value;
}

struct Coordinate {
    double latitude{0.0};
    double longitude{0.0};
};

double radians(double degrees) { return degrees * kPi / 180.0; }

double haversineDistance(const Coordinate &a, const Coordinate &b)
{
    const double lat1 = radians(a.latitude);
    const double lat2 = radians(b.latitude);
    const double dLat = lat2 - lat1;
    const double dLon = radians(b.longitude - a.longitude);
    const double h = std::sin(dLat / 2.0) * std::sin(dLat / 2.0)
        + std::cos(lat1) * std::cos(lat2)
        * std::sin(dLon / 2.0) * std::sin(dLon / 2.0);
    return 2.0 * kEarthRadiusM * std::asin(std::sqrt(std::clamp(h, 0.0, 1.0)));
}

Coordinate interpolateGreatCircle(const Coordinate &a, const Coordinate &b, double t)
{
    const double lat1 = radians(a.latitude);
    const double lon1 = radians(a.longitude);
    const double lat2 = radians(b.latitude);
    const double lon2 = radians(b.longitude);
    const double ax = std::cos(lat1) * std::cos(lon1);
    const double ay = std::cos(lat1) * std::sin(lon1);
    const double az = std::sin(lat1);
    const double bx = std::cos(lat2) * std::cos(lon2);
    const double by = std::cos(lat2) * std::sin(lon2);
    const double bz = std::sin(lat2);
    const double dot = std::clamp(ax * bx + ay * by + az * bz, -1.0, 1.0);
    const double omega = std::acos(dot);
    if (omega < 1e-12)
        return {a.latitude + (b.latitude - a.latitude) * t,
                a.longitude + (b.longitude - a.longitude) * t};
    const double sinOmega = std::sin(omega);
    if (std::abs(sinOmega) < 1e-12)
        return {a.latitude + (b.latitude - a.latitude) * t,
                a.longitude + (b.longitude - a.longitude) * t};
    const double wa = std::sin((1.0 - t) * omega) / sinOmega;
    const double wb = std::sin(t * omega) / sinOmega;
    const double x = wa * ax + wb * bx;
    const double y = wa * ay + wb * by;
    const double z = wa * az + wb * bz;
    return {std::atan2(z, std::hypot(x, y)) * 180.0 / kPi,
            std::atan2(y, x) * 180.0 / kPi};
}

QString tileKey(int zoom, int x, int y)
{
    return QStringLiteral("%1/%2/%3").arg(zoom).arg(x).arg(y);
}

bool sampleWorldPixel(int zoom, int tileSize, const QHash<QString, QImage> &tiles,
                      qint64 worldPixelX, qint64 worldPixelY, double *elevation)
{
    const qint64 worldSize = static_cast<qint64>(1 << zoom) * tileSize;
    if (worldSize <= 0 || !elevation)
        return false;
    worldPixelX %= worldSize;
    if (worldPixelX < 0)
        worldPixelX += worldSize;
    worldPixelY = std::clamp<qint64>(worldPixelY, 0, worldSize - 1);
    const int tileX = static_cast<int>(worldPixelX / tileSize);
    const int tileY = static_cast<int>(worldPixelY / tileSize);
    const int pixelX = static_cast<int>(worldPixelX % tileSize);
    const int pixelY = static_cast<int>(worldPixelY % tileSize);
    const auto it = tiles.constFind(tileKey(zoom, tileX, tileY));
    if (it == tiles.cend() || it->isNull())
        return false;
    const QRgb pixel = it->pixel(pixelX, pixelY);
    if (qAlpha(pixel) != 255)
        return false;
    *elevation = MapTilerTerrainRgbDecoder::decodeElevation(
        qRed(pixel), qGreen(pixel), qBlue(pixel));
    return std::isfinite(*elevation);
}

bool sampleCoordinate(const Coordinate &coordinate, int zoom, int tileSize,
                      const QHash<QString, QImage> &tiles, double *elevation)
{
    const qint64 worldSize = static_cast<qint64>(1 << zoom) * tileSize;
    const double latitude = std::clamp(coordinate.latitude,
                                       -kMercatorLatitudeLimit,
                                       kMercatorLatitudeLimit);
    double longitude = std::fmod(coordinate.longitude + 180.0, 360.0);
    if (longitude < 0.0)
        longitude += 360.0;
    longitude -= 180.0;
    const bool positiveDateLine = coordinate.longitude >= 180.0 - 1e-12;
    const double worldX = positiveDateLine ? static_cast<double>(worldSize - 1)
        : (longitude + 180.0) / 360.0 * static_cast<double>(worldSize);
    const double latRad = radians(latitude);
    const double worldY = (1.0 - std::asinh(std::tan(latRad)) / kPi) / 2.0
        * static_cast<double>(worldSize);
    const qint64 x0 = static_cast<qint64>(std::floor(worldX));
    const qint64 y0 = std::clamp<qint64>(
        static_cast<qint64>(std::floor(worldY)), 0, worldSize - 1);
    const qint64 x1 = (x0 + 1) % worldSize;
    const qint64 y1 = std::min<qint64>(y0 + 1, worldSize - 1);
    const double tx = worldX - std::floor(worldX);
    const double ty = std::clamp(worldY - std::floor(worldY), 0.0, 1.0);

    double values[4]{};
    if (!sampleWorldPixel(zoom, tileSize, tiles, x0, y0, &values[0])
        || !sampleWorldPixel(zoom, tileSize, tiles, x1, y0, &values[1])
        || !sampleWorldPixel(zoom, tileSize, tiles, x0, y1, &values[2])
        || !sampleWorldPixel(zoom, tileSize, tiles, x1, y1, &values[3]))
        return false;
    *elevation = (1.0 - ty) * ((1.0 - tx) * values[0] + tx * values[1])
        + ty * ((1.0 - tx) * values[2] + tx * values[3]);
    return std::isfinite(*elevation);
}
}

bool TerrainRgbRouteSampler::sampleRoute(const QVariantMap &routeSnapshot,
                                         const QVariantList &tileManifest,
                                         QVariantList *samples,
                                         QString *error,
                                         double maximumSpacingM,
                                         int maximumSamples)
{
    if (!samples || !std::isfinite(maximumSpacingM) || maximumSpacingM <= 0.0
        || maximumSamples < 2) {
        setError(error, QStringLiteral("INVALID_SAMPLER_ARGUMENTS"));
        return false;
    }
    samples->clear();
    if (routeSnapshot.value(QStringLiteral("coordinateReferenceSystem")).toString()
            != QStringLiteral("EPSG:4326")) {
        setError(error, QStringLiteral("ROUTE_CRS_MUST_BE_EPSG_4326"));
        return false;
    }
    const int zoom = tileManifest.isEmpty() ? -1
        : tileManifest.first().toMap().value(QStringLiteral("zoom")).toInt();
    if (zoom < 0 || zoom > 14) {
        setError(error, QStringLiteral("TERRAIN_TILE_MANIFEST_INVALID"));
        return false;
    }

    QHash<QString, QImage> tiles;
    if (!loadVisualTiles(tileManifest, zoom, tiles, error)) return false;
    return sampleRouteFromDecodedTiles(routeSnapshot, zoom, tiles, samples,
                                        error, maximumSpacingM, maximumSamples);
}

bool TerrainRgbRouteSampler::loadVisualTiles(const QVariantList &tileManifest, int zoom,
                                              QHash<QString,QImage> &tiles, QString *error)
{
    tiles.clear();
    if (zoom < 0 || zoom > 14) return false;
    int tileSize = 0;
    for (const QVariant &entry : tileManifest) {
        const QVariantMap metadata = entry.toMap();
        if (metadata.value(QStringLiteral("evidenceClass")).toString()
                != QStringLiteral("VISUAL_ONLY")
            || metadata.value(QStringLiteral("zoom")).toInt() != zoom) {
            setError(error, QStringLiteral("TERRAIN_TILE_PROVENANCE_OR_ZOOM_MISMATCH"));
            return false;
        }
        const int x = metadata.value(QStringLiteral("x"), -1).toInt();
        const int y = metadata.value(QStringLiteral("y"), -1).toInt();
        const QString path = metadata.value(QStringLiteral("cachePath")).toString();
        QFile file(path);
        if (x < 0 || x >= (1 << zoom) || y < 0 || y >= (1 << zoom)
            || path.isEmpty() || !file.open(QIODevice::ReadOnly)) {
            setError(error, QStringLiteral("TERRAIN_TILE_CACHE_ENTRY_UNAVAILABLE"));
            return false;
        }
        QImage image;
        if (!MapTilerTerrainRgbDecoder::decodeWebpTile(file.readAll(), &image, nullptr)) {
            setError(error, QStringLiteral("TERRAIN_TILE_CACHE_DECODE_FAILED"));
            return false;
        }
        if (tileSize == 0)
            tileSize = image.width();
        if (image.width() != tileSize || image.height() != tileSize) {
            setError(error, QStringLiteral("MIXED_TERRAIN_TILE_DIMENSIONS"));
            return false;
        }
        tiles.insert(tileKey(zoom, x, y), image);
    }
    if (tiles.isEmpty() || tileSize < 2) {
        setError(error, QStringLiteral("TERRAIN_TILE_SET_EMPTY"));
        return false;
    }
    return true;
}

bool TerrainRgbRouteSampler::visualRange(const QHash<QString,QImage> &tiles, int zoom,
                                         double south, double west, double north, double east,
                                         double &low, double &high)
{
    if (tiles.isEmpty() || zoom<0 || zoom>14 || !(south>=-85 && north<=85 && south<=north)
            || !(west>=-180 && east<=180 && west<=east)) return false;
    const int size=tiles.constBegin().value().width();
    if (size!=256 && size!=512) return false;
    if (south==north && west==east) {
        if (!sampleCoordinate({south,west},zoom,size,tiles,&low)) return false;
        high=low;
        return true;
    }
    const double world=double(1<<zoom)*size;
    const auto x=[world](double lon){return int(std::floor((lon+180)/360*world));};
    const auto y=[world](double lat){return int(std::floor((1-std::asinh(std::tan(radians(lat)))/kPi)*0.5*world));};
    const int x0=x(west), x1=x(east)+1, y0=y(north), y1=y(south)+1;
    if (qint64(x1-x0+1)*(y1-y0+1)>1000000) return false;
    low=std::numeric_limits<double>::infinity();
    high=-low;
    for (int j=y0;j<=y1;++j) for (int i=x0;i<=x1;++i) {
        double z;
        if (!sampleWorldPixel(zoom,size,tiles,i,j,&z)) return false;
        low=std::min(low,z);
        high=std::max(high,z);
    }
    return true;
}

bool TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
    const QVariantMap &routeSnapshot, int zoom,
    const QHash<QString, QImage> &tiles, QVariantList *samples,
    QString *error, double maximumSpacingM, int maximumSamples)
{
    if (!samples || !std::isfinite(maximumSpacingM) || maximumSpacingM <= 0.0
        || maximumSamples < 2 || zoom < 0 || zoom > 14) {
        setError(error, QStringLiteral("INVALID_SAMPLER_ARGUMENTS"));
        return false;
    }
    samples->clear();
    if (routeSnapshot.value(QStringLiteral("coordinateReferenceSystem")).toString()
            != QStringLiteral("EPSG:4326")) {
        setError(error, QStringLiteral("ROUTE_CRS_MUST_BE_EPSG_4326"));
        return false;
    }
    int tileSize = 0;
    for (auto it = tiles.cbegin(); it != tiles.cend(); ++it) {
        if (it.value().isNull() || it.value().width() != it.value().height()
            || it.value().width() < 2
            || (tileSize != 0 && it.value().width() != tileSize)) {
            setError(error, QStringLiteral("INVALID_DECODED_TILE_SET"));
            return false;
        }
        tileSize = it.value().width();
    }
    if (tiles.isEmpty()) {
        setError(error, QStringLiteral("TERRAIN_TILE_SET_EMPTY"));
        return false;
    }

    const QVariantList waypoints = routeSnapshot.value(QStringLiteral("waypoints")).toList();
    if (waypoints.size() < 2) {
        setError(error, QStringLiteral("ROUTE_REQUIRES_AT_LEAST_TWO_WAYPOINTS"));
        return false;
    }
    QVector<Coordinate> coordinates;
    QVector<double> waypointAgl;
    QVector<int> originalIndices;
    bool comparableAgl = true;
    coordinates.reserve(waypoints.size());
    for (int waypointIndex = 0; waypointIndex < waypoints.size(); ++waypointIndex) {
        const QVariantMap point = waypoints[waypointIndex].toMap();
        const double lat = point.value(QStringLiteral("latitudeDeg"),
                                       std::numeric_limits<double>::quiet_NaN()).toDouble();
        const double lon = point.value(QStringLiteral("longitudeDeg"),
                                       std::numeric_limits<double>::quiet_NaN()).toDouble();
        if (!std::isfinite(lat) || !std::isfinite(lon)
            || lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) {
            setError(error, QStringLiteral("ROUTE_WAYPOINT_COORDINATE_INVALID"));
            return false;
        }
        const Coordinate candidate{lat, lon};
        bool altitudeOk = false;
        const double altitude = point.value(QStringLiteral("altitudeM")).toDouble(&altitudeOk);
        comparableAgl = comparableAgl && altitudeOk && std::isfinite(altitude)
            && altitude >= 0.0
            && point.value(QStringLiteral("altitudeReference")).toString() == QStringLiteral("AGL");
        if (coordinates.isEmpty()
            || haversineDistance(coordinates.last(), candidate) > 0.01) {
            coordinates.push_back(candidate);
            waypointAgl.push_back(altitude);
            originalIndices.push_back(waypointIndex);
        } else if (waypointAgl.last() != altitude) {
            // A vertical-only leg cannot be represented on this distance axis.
            comparableAgl = false;
        }
    }

    if (coordinates.size() < 2) {
        setError(error, QStringLiteral("ROUTE_HAS_NO_DISTINCT_WAYPOINTS"));
        return false;
    }

    // Bind the visual profile to the exact route revision and decoded tile
    // pixels. This identity remains VISUAL_ONLY and is never DEM evidence.
    QCryptographicHash snapshotHash(QCryptographicHash::Sha256);
    const auto addSnapshotField = [&snapshotHash](const QString &value) {
        const QByteArray bytes = value.toUtf8();
        snapshotHash.addData(bytes);
        snapshotHash.addData("|", 1);
    };
    addSnapshotField(QStringLiteral("MAPTILER_TERRAIN_RGB_V2"));
    addSnapshotField(QString::number(zoom));
    addSnapshotField(routeSnapshot.value(QStringLiteral("missionId")).toString());
    addSnapshotField(routeSnapshot.value(QStringLiteral("routeId")).toString());
    addSnapshotField(routeSnapshot.value(QStringLiteral("routeVersion")).toString());
    addSnapshotField(routeSnapshot.value(QStringLiteral("calculationInputVersion")).toString());
    addSnapshotField(routeSnapshot.value(QStringLiteral("coordinateReferenceSystem")).toString());
    for (const QVariant &waypoint : waypoints) {
        const QVariantMap point = waypoint.toMap();
        addSnapshotField(point.value(QStringLiteral("waypointId")).toString());
        addSnapshotField(QString::number(
            point.value(QStringLiteral("latitudeDeg")).toDouble(), 'g', 17));
        addSnapshotField(QString::number(
            point.value(QStringLiteral("longitudeDeg")).toDouble(), 'g', 17));
        addSnapshotField(point.value(QStringLiteral("altitudeM")).toString());
        addSnapshotField(point.value(QStringLiteral("altitudeReference")).toString());
        addSnapshotField(point.value(QStringLiteral("mandatory")).toString());
    }
    const QVariantMap constraints = routeSnapshot.value(QStringLiteral("constraints")).toMap();
    addSnapshotField(QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(constraints)).toJson(QJsonDocument::Compact)));
    const QVariantMap followPolicy = routeSnapshot.value(QStringLiteral("terrainFollowing")).toMap();
    addSnapshotField(QString::fromUtf8(QJsonDocument(QJsonObject::fromVariantMap(followPolicy)).toJson(QJsonDocument::Compact)));
    const QVariantList routeSegments = routeSnapshot.value(QStringLiteral("segments")).toList();
    for (const QVariant &entry : routeSegments)
        addSnapshotField(entry.toMap().value(QStringLiteral("nominalSpeedMps")).toString());
    QStringList tileKeys = tiles.keys();
    std::sort(tileKeys.begin(), tileKeys.end());
    for (const QString &key : tileKeys) {
        const QImage canonical = tiles.value(key).convertToFormat(QImage::Format_RGBA8888);
        addSnapshotField(key);
        addSnapshotField(QStringLiteral("%1x%2").arg(canonical.width()).arg(canonical.height()));
        snapshotHash.addData(reinterpret_cast<const char *>(canonical.constBits()),
                             canonical.sizeInBytes());
    }
    const QString snapshotId = QStringLiteral("MAPTILER-VISUAL-SHA256:")
        + QString::fromLatin1(snapshotHash.result().toHex());

    QVector<double> segmentDistances;
    double totalDistance = 0.0;
    for (int i = 1; i < coordinates.size(); ++i) {
        const double distance = haversineDistance(coordinates[i - 1], coordinates[i]);
        if (!std::isfinite(distance)) {
            setError(error, QStringLiteral("ROUTE_GEODESIC_DISTANCE_INVALID"));
            return false;
        }
        segmentDistances.push_back(distance);
        totalDistance += distance;
    }
    if (totalDistance <= 0.01) {
        setError(error, QStringLiteral("ROUTE_LENGTH_TOO_SHORT"));
        return false;
    }
    const int estimatedSamples = 1 + static_cast<int>(std::ceil(totalDistance / maximumSpacingM))
        + coordinates.size();
    if (estimatedSamples > maximumSamples) {
        setError(error, QStringLiteral("ROUTE_SAMPLE_LIMIT_EXCEEDED"));
        return false;
    }

    // Advisory comparison only: endpoint AGL is converted using the same
    // visual terrain pixels. An unknown vertical datum/accuracy is NOT qualified
    // DEM evidence and no positive sampled gap implies flight readiness.
    QVector<double> endpointElevation;
    if (comparableAgl) {
        for (const Coordinate &coordinate : coordinates) {
            double ground = 0.0;
            if (!sampleCoordinate(coordinate, zoom, tileSize, tiles, &ground)) {
                setError(error, QStringLiteral("ROUTE_POINT_OUTSIDE_TERRAIN_TILE_COVERAGE_OR_NODATA"));
                return false;
            }
            endpointElevation.push_back(ground);
        }
    }
    bool clearanceOk = false;
    const double requestedClearance = constraints.value(QStringLiteral("minimumClearanceM"))
        .toDouble(&clearanceOk);
    clearanceOk = clearanceOk && std::isfinite(requestedClearance) && requestedClearance >= 0.0;

    double cumulativeDistance = 0.0;
    for (int segment = 0; segment < segmentDistances.size(); ++segment) {
        const double distance = segmentDistances[segment];
        const int steps = std::max(1, static_cast<int>(std::ceil(distance / maximumSpacingM)));
        const int firstStep = segment == 0 ? 0 : 1;
        for (int step = firstStep; step <= steps; ++step) {
            const double fraction = static_cast<double>(step) / steps;
            const Coordinate coordinate = interpolateGreatCircle(
                coordinates[segment], coordinates[segment + 1], fraction);
            double elevation = 0.0;
            if (!sampleCoordinate(coordinate, zoom, tileSize, tiles, &elevation)) {
                samples->clear();
                setError(error, QStringLiteral("ROUTE_POINT_OUTSIDE_TERRAIN_TILE_COVERAGE_OR_NODATA"));
                return false;
            }
            const double progress = (cumulativeDistance + distance * fraction) / totalDistance;
            QVariantMap sample{
                {QStringLiteral("progress"), progress},
                {QStringLiteral("distanceM"), cumulativeDistance + distance * fraction},
                {QStringLiteral("latitudeDeg"), coordinate.latitude},
                {QStringLiteral("longitudeDeg"), coordinate.longitude},
                {QStringLiteral("segmentIndex"), originalIndices[segment + 1] - 1},
                {QStringLiteral("elevationM"), elevation},
                {QStringLiteral("snapshotId"), snapshotId},
                {QStringLiteral("sourceId"), QStringLiteral("MAPTILER_TERRAIN_RGB_V2")},
                {QStringLiteral("verticalDatum"), QStringLiteral("UNKNOWN")},
                {QStringLiteral("verticalAccuracy"), QStringLiteral("UNKNOWN")},
                {QStringLiteral("evidenceClass"), QStringLiteral("VISUAL_ONLY")}
            };
            if (comparableAgl) {
                const double from = endpointElevation[segment] + waypointAgl[segment];
                const double to = endpointElevation[segment + 1] + waypointAgl[segment + 1];
                const double trajectory = from + (to - from) * fraction;
                const double clearance = trajectory - elevation;
                if (!std::isfinite(trajectory) || !std::isfinite(clearance)) {
                    samples->clear();
                    setError(error, QStringLiteral("VISUAL_TRAJECTORY_NON_FINITE"));
                    return false;
                }
                sample.insert(QStringLiteral("visualTrajectoryElevationM"), trajectory);
                sample.insert(QStringLiteral("visualClearanceM"), clearance);
                sample.insert(QStringLiteral("visualIntersection"), clearance <= 0.0);
                if (clearanceOk)
                    sample.insert(QStringLiteral("visualBelowMinimum"), clearance < requestedClearance);
            }
            samples->push_back(sample);
            if (samples->size() > maximumSamples) {
                samples->clear();
                setError(error, QStringLiteral("ROUTE_SAMPLE_LIMIT_EXCEEDED"));
                return false;
            }
        }
        cumulativeDistance += distance;
    }
    if (samples->size() < 2) {
        samples->clear();
        setError(error, QStringLiteral("ROUTE_PROFILE_INCOMPLETE"));
        return false;
    }
    // Terrain following is a separate, automatic SIL design profile. Never
    // mutate a canonical route, mark evidence qualified, or grant READY.
    if (routeSnapshot.value(QStringLiteral("generatorId")).toString()
            == QStringLiteral("MT01-SIL-PREVIEW")) {
        using namespace bluesky::planning;
        TerrainFollowingPlan plan;
        bool validPolicy = comparableAgl && clearanceOk
            && coordinates.size() == waypoints.size()
            && followPolicy.value(QStringLiteral("policyId")).toString() == QStringLiteral("MAVIC-3E-SIL-TERRAIN-1")
            && followPolicy.value(QStringLiteral("evidenceClass")).toString() == QStringLiteral("DERIVED_SCENARIO")
            && routeSegments.size() + 1 == waypoints.size();
        const auto numeric = [&validPolicy](const QVariantMap &map, const QString &key) {
            bool ok = false;
            const double value = map.value(key).toDouble(&ok);
            validPolicy = validPolicy && ok && std::isfinite(value);
            return value;
        };
        TerrainFollowingLimits limits{
            numeric(followPolicy, QStringLiteral("targetAglM")),
            numeric(constraints, QStringLiteral("minimumAltitudeM")),
            numeric(constraints, QStringLiteral("maximumAltitudeM")),
            requestedClearance,
            numeric(followPolicy, QStringLiteral("minSpeedMps")),
            numeric(followPolicy, QStringLiteral("maxSpeedMps")),
            numeric(followPolicy, QStringLiteral("maxClimbMps")),
            numeric(followPolicy, QStringLiteral("maxDescentMps")),
            numeric(followPolicy, QStringLiteral("maxVerticalAccelerationMps2")),
            numeric(followPolicy, QStringLiteral("maxDurationS"))
        };
        // Exact target AGL at every original waypoint (including mandatory
        // points) preserves the mapping design footprint at the sample nodes.
        // Do not change any original position, target height or identity.
        bool mappingAltitudeConflict = false;
        for (double altitude : waypointAgl)
            mappingAltitudeConflict = mappingAltitudeConflict
                || std::abs(altitude - limits.target_agl_m) >= 1e-6;
        for (const QVariant &entry : routeSegments) {
            const double speed = numeric(entry.toMap(), QStringLiteral("nominalSpeedMps"));
            validPolicy = validPolicy && speed > 0.0;
            limits.maximum_speed_mps = std::min(limits.maximum_speed_mps, speed);
        }
        // Reject values outside the exact scenario envelope.
        validPolicy = validPolicy && limits.minimum_speed_mps >= 1.0
            && limits.maximum_speed_mps <= 15.0 && limits.maximum_climb_mps <= 3.0
            && limits.maximum_descent_mps <= 3.0
            && limits.maximum_vertical_acceleration_mps2 <= 1.0
            && limits.maximum_duration_s <= 2700.0;
        if (validPolicy && !mappingAltitudeConflict) {
            std::vector<TerrainFollowingNode> nodes;
            nodes.reserve(static_cast<std::size_t>(samples->size()));
            for (const QVariant &entry : *samples) {
                const QVariantMap p = entry.toMap();
                nodes.push_back({p.value(QStringLiteral("distanceM")).toDouble(),
                                 p.value(QStringLiteral("elevationM")).toDouble()});
            }
            plan = planTerrainFollowing(nodes, limits);
        }
        QString status = QStringLiteral("INVALID_INPUT");
        switch (plan.status) {
        case TerrainFollowingStatus::InvalidInput: break;
        case TerrainFollowingStatus::AltitudeConflict: status = QStringLiteral("ALTITUDE_CONFLICT"); break;
        case TerrainFollowingStatus::SpeedConflict: status = QStringLiteral("SPEED_CONFLICT"); break;
        case TerrainFollowingStatus::DurationConflict: status = QStringLiteral("DURATION_CONFLICT"); break;
        case TerrainFollowingStatus::Candidate: status = QStringLiteral("CANDIDATE"); break;
        }
        if (validPolicy && mappingAltitudeConflict)
            status = QStringLiteral("MAPPING_ALTITUDE_CONFLICT");
        for (int i = 0; i < samples->size(); ++i) {
            QVariantMap p = samples->at(i).toMap();
            p.insert(QStringLiteral("terrainFollowingStatus"), status);
            if (plan.status == TerrainFollowingStatus::Candidate) {
                p.insert(QStringLiteral("followingElevationM"), plan.elevation_m[static_cast<std::size_t>(i)]);
                p.insert(QStringLiteral("followingSlope"), plan.slope[static_cast<std::size_t>(i)]);
                p.insert(QStringLiteral("followingAglM"), limits.target_agl_m);
                p.insert(QStringLiteral("followingSpeedMps"), plan.speed_mps);
                p.insert(QStringLiteral("followingElapsedS"),
                         p.value(QStringLiteral("distanceM")).toDouble() / plan.speed_mps);
                p.insert(QStringLiteral("followingDurationS"), plan.duration_s);
            }
            (*samples)[i] = p;
        }
    }
    if (error)
        error->clear();
    return true;
}
