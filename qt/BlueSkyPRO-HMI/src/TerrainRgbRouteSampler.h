#pragma once

#include <QHash>
#include <QImage>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

class TerrainRgbRouteSampler final
{
public:
    static bool loadVisualTiles(const QVariantList &manifest, int zoom,
                                QHash<QString,QImage> &tiles, QString *error = nullptr);
    // Point queries use the same bilinear sampler as the work route. For
    // areas, include all four support pixels of every overlapping DEM cell.
    static bool visualRange(const QHash<QString,QImage> &tiles, int zoom,
                            double south, double west, double north, double east,
                            double &low, double &high);
    // Samples a canonical EPSG:4326 route against cached MapTiler Terrain RGB tiles.
    // Output is visual context only and is not DEM or clearance evidence.
    // Comparable AGL routes also include advisory sampled trajectory elevation,
    // clearance, and conflict flags. Unknown datum/accuracy never grants readiness.
    // Testable decoded-tile entry point; keys use the canonical "z/x/y" form.
    static bool sampleRouteFromDecodedTiles(const QVariantMap &routeSnapshot, int zoom,
                                            const QHash<QString, QImage> &tiles,
                                            QVariantList *samples,
                                            QString *error = nullptr,
                                            double maximumSpacingM = 25.0,
                                            int maximumSamples = 100000);

    static bool sampleRoute(const QVariantMap &routeSnapshot,
                            const QVariantList &tileManifest,
                            QVariantList *samples,
                            QString *error = nullptr,
                            double maximumSpacingM = 25.0,
                            int maximumSamples = 100000);
};
