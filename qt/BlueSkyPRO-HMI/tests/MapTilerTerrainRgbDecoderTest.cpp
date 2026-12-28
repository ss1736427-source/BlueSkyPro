#include "MapTilerTerrainRgbDecoder.h"

#include <QCoreApplication>
#include <QDebug>
#include <QImageReader>
#include <QStringList>
#include <QUrlQuery>

#include <cassert>
#include <cmath>

static QRgb encode(double elevationM, int alpha = 255)
{
    const auto encoded = static_cast<quint32>(std::llround((elevationM + 10000.0) * 10.0));
    return qRgba((encoded >> 16) & 0xff, (encoded >> 8) & 0xff, encoded & 0xff, alpha);
}

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    if (app.arguments().contains(QStringLiteral("--deployed-runtime")))
        QCoreApplication::setLibraryPaths(QStringList{QCoreApplication::applicationDirPath()});

    // Fixtures generated independently of Qt with libwebp in lossless mode.
    // Four equally sized quadrants encode 100, 200, 300 and 400 m respectively.
    // Unlike QImage-only tests, these exercise the actual installed WebP plugin.
    const QByteArray tile256 = QByteArray::fromBase64(
        "UklGRjYAAABXRUJQVlA4TCoAAAAv/8A/AB9wS/4JOAbQ/IdHBMgELJRUUkn3Eiyi/xNwfLj+E3jFg+s/gQc=");
    const QByteArray tile512 = QByteArray::fromBase64(
        "UklGRkoAAABXRUJQVlA4TD4AAAAv/8F/AB9wS/4JOAbQ/IdHBAyyjfSSL/mSDzCARvR/Aj5/ef7jP/7jP/7jP/5juM1Pnv/4j//4j//4j/8YDg==");
    const QByteArray tile128 = QByteArray::fromBase64(
        "UklGRjQAAABXRUJQVlA4TCcAAAAvf8AfAB9wS/4JOAbQ/IdHhIFIgMSTnvSkkQWUiP5PwPGw3xUH+x0A");
    if (!QImageReader::supportedImageFormats().contains(QByteArrayLiteral("webp"))) {
        qCritical("Qt Image Formats WebP runtime plugin unavailable");
        return 1;
    }
    const QByteArray fixtures[] = {tile256, tile512};
    for (int i = 0; i < 2; ++i) {
        const int size = i == 0 ? 256 : 512;
        QImage decoded;
        QString decodeError;
        if (!MapTilerTerrainRgbDecoder::decodeWebpTile(fixtures[i], &decoded, &decodeError)) {
            qCritical() << "Native DEM WebP fixture decode failed:" << decodeError;
            return 2;
        }
        assert(decoded.width() == size && decoded.height() == size);
        assert(decoded.pixel(0, 0) == encode(100.0));
        assert(decoded.pixel(size - 1, 0) == encode(200.0));
        assert(decoded.pixel(0, size - 1) == encode(300.0));
        assert(decoded.pixel(size - 1, size - 1) == encode(400.0));
        double interpolated = 0.0;
        assert(MapTilerTerrainRgbDecoder::sampleElevation(decoded, size / 2.0 - 0.5,
                                                           size / 2.0 - 0.5, &interpolated, &decodeError));
        assert(std::abs(interpolated - 250.0) <= 0.051);
        assert(decodeError.isEmpty());
    }
    QImage rejected;
    QString rejectedReason;
    assert(!MapTilerTerrainRgbDecoder::decodeWebpTile(tile128, &rejected, &rejectedReason));
    assert(rejectedReason.contains(QStringLiteral("256x256 or 512x512")));
    assert(!MapTilerTerrainRgbDecoder::decodeWebpTile(QByteArrayLiteral("invalid-payload"), &rejected, &rejectedReason));
    assert(rejectedReason.contains(QStringLiteral("payload invalid")));
    assert(!MapTilerTerrainRgbDecoder::decodeWebpTile(QByteArray(), &rejected, &rejectedReason));
    assert(rejectedReason.contains(QStringLiteral("payload is empty")));

    const double known = MapTilerTerrainRgbDecoder::decodeElevation(1, 134, 160);
    const double expected = -10000.0 + (1.0 * 65536.0 + 134.0 * 256.0 + 160.0) * 0.1;
    assert(std::abs(known - expected) < 1e-9);
    assert(!std::isfinite(MapTilerTerrainRgbDecoder::decodeElevation(-1, 0, 0)));
    assert(!std::isfinite(MapTilerTerrainRgbDecoder::decodeElevation(0, 256, 0)));

    QImage tile(2, 2, QImage::Format_ARGB32);
    tile.setPixel(0, 0, encode(100.0));
    tile.setPixel(1, 0, encode(200.0));
    tile.setPixel(0, 1, encode(300.0));
    tile.setPixel(1, 1, encode(400.0));

    double sampled = 0.0;
    QString error;
    assert(MapTilerTerrainRgbDecoder::sampleElevation(tile, 0.5, 0.5, &sampled, &error));
    assert(std::abs(sampled - 250.0) <= 0.051);
    assert(error.isEmpty());

    assert(!MapTilerTerrainRgbDecoder::sampleElevation(tile, -0.1, 0.5, &sampled, &error));
    assert(!error.isEmpty());
    assert(!MapTilerTerrainRgbDecoder::sampleElevation(tile, 0.5, 0.5, nullptr, &error));

    tile.setPixel(1, 1, encode(400.0, 0));
    assert(!MapTilerTerrainRgbDecoder::sampleElevation(tile, 0.5, 0.5, &sampled, &error));

    const QUrl url = MapTilerTerrainRgbDecoder::buildTileUrl(12, 2200, 1400,
                                                             QStringLiteral("test-key"), &error);
    assert(url.isValid());
    assert(url.host() == QStringLiteral("api.maptiler.com"));
    assert(url.path() == QStringLiteral("/tiles/terrain-rgb-v2/12/2200/1400.webp"));
    assert(QUrlQuery(url).queryItemValue(QStringLiteral("key")) == QStringLiteral("test-key"));
    assert(error.isEmpty());

    assert(!MapTilerTerrainRgbDecoder::buildTileUrl(15, 0, 0, QStringLiteral("key"), &error).isValid());
    assert(!MapTilerTerrainRgbDecoder::buildTileUrl(2, 4, 0, QStringLiteral("key"), &error).isValid());
    assert(!MapTilerTerrainRgbDecoder::buildTileUrl(2, 0, 0, QString(), &error).isValid());

    return 0;
}
