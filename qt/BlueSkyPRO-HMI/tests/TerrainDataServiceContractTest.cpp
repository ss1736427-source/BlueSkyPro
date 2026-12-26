#include "TerrainDataService.h"
#include "TerrainRgbRouteSampler.h"
#include <QCoreApplication>
#ifdef NDEBUG
#undef NDEBUG
#endif
#include <cassert>
#include <cmath>
#include <QHash>
#include <QImage>
#include <QRgb>

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    TerrainDataService service;
    assert(service.state() == QStringLiteral("IDLE"));
    assert(service.completedTiles() == 0);
    assert(service.totalTiles() == 0);
    assert(!service.requestVisualContextTiles(QString(), 10.0, 20.0, 11.0, 21.0,
                                               8, QStringLiteral("key")));
    assert(!service.requestVisualContextTiles(QStringLiteral("mission"), 10.0, 20.0,
                                               11.0, 21.0, 8, QString()));
    assert(!service.requestVisualContextTiles(QStringLiteral("mission"), 10.0, 20.0,
                                               11.0, 21.0, 15, QStringLiteral("key")));
    assert(service.state() == QStringLiteral("IDLE"));

    QVariantList samples;
    QString error;
    QVariantMap route{
        {QStringLiteral("coordinateReferenceSystem"), QStringLiteral("EPSG:3857")}
    };
    assert(!TerrainRgbRouteSampler::sampleRoute(route, {}, &samples, &error));
    assert(samples.isEmpty());
    assert(error == QStringLiteral("ROUTE_CRS_MUST_BE_EPSG_4326"));
    route.insert(QStringLiteral("coordinateReferenceSystem"), QStringLiteral("EPSG:4326"));
    assert(!TerrainRgbRouteSampler::sampleRoute(route, {}, &samples, &error));
    assert(error == QStringLiteral("TERRAIN_TILE_MANIFEST_INVALID"));

    // Exercise bilinear interpolation across the x=256 tile seam at z=1.
    // The route midpoint maps to world pixel x=255.5; adjacent tiles contain
    // deliberately different elevations to expose seam discontinuity.
    const auto encodedTerrainPixel = [](int elevationM) {
        const int encoded = qRound((elevationM + 10000.0) * 10.0);
        return qRgba((encoded >> 16) & 0xff, (encoded >> 8) & 0xff,
                     encoded & 0xff, 255);
    };
    QImage westTile(256, 256, QImage::Format_ARGB32);
    QImage eastTile(256, 256, QImage::Format_ARGB32);
    westTile.fill(encodedTerrainPixel(100));
    eastTile.fill(encodedTerrainPixel(200));
    QHash<QString, QImage> tiles{
        {QStringLiteral("1/0/1"), westTile},
        {QStringLiteral("1/1/1"), eastTile}
    };
    const QVariantMap routeAcrossSeam{
        {QStringLiteral("coordinateReferenceSystem"), QStringLiteral("EPSG:4326")},
        {QStringLiteral("waypoints"), QVariantList{
            QVariantMap{{QStringLiteral("latitudeDeg"), 0.0},
                        {QStringLiteral("longitudeDeg"), -0.35246182}},
            QVariantMap{{QStringLiteral("latitudeDeg"), 0.0},
                        {QStringLiteral("longitudeDeg"), -0.35066318}}
        }}
    };
    assert(TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        routeAcrossSeam, 1, tiles, &samples, &error));
    assert(samples.size() >= 2);
    double closestProgress = 1.0;
    double midpointElevation = 0.0;
    for (const QVariant &sample : samples) {
        const QVariantMap point = sample.toMap();
        const double distance = std::abs(point.value(QStringLiteral("progress")).toDouble() - 0.5);
        if (distance < closestProgress) {
            closestProgress = distance;
            midpointElevation = point.value(QStringLiteral("elevationM")).toDouble();
        }
        assert(point.value(QStringLiteral("evidenceClass")).toString()
               == QStringLiteral("VISUAL_ONLY"));
    }
    assert(closestProgress < 1e-6);
    assert(std::abs(midpointElevation - 150.0) < 0.2);
    const QString visualSnapshotId = samples.first().toMap()
        .value(QStringLiteral("snapshotId")).toString();
    assert(visualSnapshotId.startsWith(QStringLiteral("MAPTILER-VISUAL-SHA256:")));
    for (const QVariant &sample : samples) {
        const QVariantMap point = sample.toMap();
        assert(point.value(QStringLiteral("snapshotId")).toString() == visualSnapshotId);
        assert(point.value(QStringLiteral("sourceId")).toString()
               == QStringLiteral("MAPTILER_TERRAIN_RGB_V2"));
        assert(point.value(QStringLiteral("verticalDatum")).toString()
               == QStringLiteral("UNKNOWN"));
        assert(point.value(QStringLiteral("verticalAccuracy")).toString()
               == QStringLiteral("UNKNOWN"));
        assert(point.value(QStringLiteral("evidenceClass")).toString()
               == QStringLiteral("VISUAL_ONLY"));
    }

    // A changed route geometry must produce a different immutable snapshot ID.
    QVariantMap changedRoute = routeAcrossSeam;
    QVariantList changedWaypoints = routeAcrossSeam.value(QStringLiteral("waypoints")).toList();
    QVariantMap changedFirstPoint = changedWaypoints.first().toMap();
    changedFirstPoint.insert(QStringLiteral("longitudeDeg"), -0.35245182);
    changedWaypoints[0] = changedFirstPoint;
    changedRoute.insert(QStringLiteral("waypoints"), changedWaypoints);
    assert(TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        changedRoute, 1, tiles, &samples, &error));
    assert(samples.first().toMap().value(QStringLiteral("snapshotId")).toString()
           != visualSnapshotId);

    // A changed source tile must produce a different immutable snapshot ID.
    eastTile.fill(encodedTerrainPixel(210));
    tiles.insert(QStringLiteral("1/1/1"), eastTile);
    assert(TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        routeAcrossSeam, 1, tiles, &samples, &error));
    assert(samples.first().toMap().value(QStringLiteral("snapshotId")).toString()
           != visualSnapshotId);

    // Transparent Terrain RGB pixels are NoData: reject the whole profile,
    // never return a partial series.
    eastTile.setPixel(0, 0, qRgba(0, 0, 0, 0));
    tiles.insert(QStringLiteral("1/1/1"), eastTile);
    assert(!TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        routeAcrossSeam, 1, tiles, &samples, &error));
    assert(samples.isEmpty());
    assert(error == QStringLiteral("ROUTE_POINT_OUTSIDE_TERRAIN_TILE_COVERAGE_OR_NODATA"));
    // Interior ridge: both endpoint AGL values are safe at their own ground
    // elevations but the straight absolute-height trajectory hits the ridge.
    westTile.fill(encodedTerrainPixel(100));
    eastTile.fill(encodedTerrainPixel(100));
    for (int y = 0; y < eastTile.height(); ++y)
        eastTile.setPixel(0, y, encodedTerrainPixel(250));
    tiles.insert(QStringLiteral("1/0/1"), westTile);
    tiles.insert(QStringLiteral("1/1/1"), eastTile);
    const auto ridgeRoute = [](double agl, const QString &reference) {
        return QVariantMap{
            {QStringLiteral("coordinateReferenceSystem"), QStringLiteral("EPSG:4326")},
            {QStringLiteral("constraints"), QVariantMap{{QStringLiteral("minimumClearanceM"), 20.0}}},
            {QStringLiteral("waypoints"), QVariantList{
                QVariantMap{{QStringLiteral("latitudeDeg"), 0.0},
                            {QStringLiteral("longitudeDeg"), -0.703125},
                            {QStringLiteral("altitudeM"), agl},
                            {QStringLiteral("altitudeReference"), reference}},
                QVariantMap{{QStringLiteral("latitudeDeg"), 0.0},
                            {QStringLiteral("longitudeDeg"), 0.703125},
                            {QStringLiteral("altitudeM"), agl},
                            {QStringLiteral("altitudeReference"), reference}}
            }}
        };
    };
    assert(TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        ridgeRoute(50.0, QStringLiteral("AGL")), 1, tiles, &samples, &error, 10000.0));
    const auto firstRidgeSnapshot = samples.first().toMap().value(QStringLiteral("snapshotId"));
    assert(std::abs(samples.first().toMap().value(QStringLiteral("visualClearanceM")).toDouble() - 50.0) < 0.01);
    assert(std::abs(samples.last().toMap().value(QStringLiteral("visualClearanceM")).toDouble() - 50.0) < 0.01);
    bool intersection = false;
    for (const auto &sample : samples) {
        const auto p = sample.toMap();
        assert(p.value(QStringLiteral("evidenceClass")).toString() == QStringLiteral("VISUAL_ONLY"));
        intersection = intersection || p.value(QStringLiteral("visualIntersection")).toBool();
    }
    assert(intersection);
    assert(TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        ridgeRoute(160.0, QStringLiteral("AGL")), 1, tiles, &samples, &error, 10000.0));
    bool belowMinimum = false;
    for (const auto &sample : samples) {
        const auto p = sample.toMap();
        assert(!p.value(QStringLiteral("visualIntersection")).toBool());
        belowMinimum = belowMinimum || p.value(QStringLiteral("visualBelowMinimum")).toBool();
    }
    assert(belowMinimum);
    assert(samples.first().toMap().value(QStringLiteral("snapshotId")) != firstRidgeSnapshot);
    assert(TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        ridgeRoute(200.0, QStringLiteral("AGL")), 1, tiles, &samples, &error, 10000.0));
    for (const auto &sample : samples) {
        const auto p = sample.toMap();
        assert(!p.value(QStringLiteral("visualIntersection")).toBool());
        assert(!p.value(QStringLiteral("visualBelowMinimum")).toBool());
        assert(p.value(QStringLiteral("evidenceClass")).toString() == QStringLiteral("VISUAL_ONLY"));
    }
    assert(TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
        ridgeRoute(200.0, QStringLiteral("AMSL")), 1, tiles, &samples, &error, 10000.0));
    for (const auto &sample : samples)
        assert(!sample.toMap().contains(QStringLiteral("visualClearanceM")));
    return 0;
}
