#include "TerrainDataService.h"

#include "MapTilerTerrainRgbDecoder.h"
#include "TerrainRgbTileMatrix.h"
#include "TerrainRgbRouteSampler.h"
#include "TerrainDownloadPolicy.h"

#include <limits>

#include <QDir>
#include <QDateTime>
#include <QDebug>
#include <QFile>
#include <QFileInfo>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QSaveFile>
#include <QTimer>
#include <QStandardPaths>
#include <QUrl>
#include <QFutureWatcher>
#include <QtConcurrent>

#include <algorithm>
#include <cmath>
#include <QtMath>

TerrainDataService::TerrainDataService(QObject *parent)
    : QObject(parent), m_network(this)
{
    const QString base = QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation);
    m_cacheDirectory = QDir(base).filePath(QStringLiteral("terrain/maptiler-terrain-rgb-v2"));
    QDir().mkpath(m_cacheDirectory);
    m_retryTimer.setSingleShot(true);
    connect(&m_retryTimer, &QTimer::timeout, this, &TerrainDataService::pump);
}

QString TerrainDataService::state() const { return m_state; }
QString TerrainDataService::lastError() const { return m_lastError; }
int TerrainDataService::completedTiles() const { return m_completedCount; }
int TerrainDataService::totalTiles() const { return m_totalCount; }

void TerrainDataService::setState(const QString &value)
{
    if (m_state == value)
        return;
    m_state = value;
    emit stateChanged();
}

void TerrainDataService::setError(const QString &value)
{
    if (m_lastError == value)
        return;
    m_lastError = value;
    emit lastErrorChanged();
}

QString TerrainDataService::cachePath(int zoom, int x, int y) const
{
    return QDir(m_cacheDirectory).filePath(
        QStringLiteral("%1/%2/%3.webp").arg(zoom).arg(x).arg(y));
}

bool TerrainDataService::validCachedTile(const QString &path, QImage *decoded) const
{
    const QFileInfo info(path);
    const auto modified = info.lastModified().toUTC();
    const auto now = QDateTime::currentDateTimeUtc();
    if (!modified.isValid() || modified > now || modified.addDays(29) <= now)
        return false;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly) || file.size() <= 0
        || file.size() > kMaximumPayloadBytes)
        return false;
    QImage image;
    if (!MapTilerTerrainRgbDecoder::decodeWebpTile(file.readAll(), &image))
        return false;
    if (decoded)
        *decoded = image;
    return true;
}

bool TerrainDataService::requestVisualContextTiles(
    const QString &missionId, double southDeg, double westDeg,
    double northDeg, double eastDeg, int zoom, const QString &apiKey)
{
    const QString id = missionId.trimmed();
    if (id.isEmpty() || apiKey.trimmed().isEmpty()) {
        setError(QStringLiteral("MISSION_ID_AND_MAPTILER_CREDENTIAL_REQUIRED"));
        return false;
    }
    if (!m_active.isEmpty() || !m_queue.isEmpty()) {
        setError(QStringLiteral("TERRAIN_ACQUISITION_ALREADY_ACTIVE"));
        return false;
    }

    QVector<TerrainRgbTileCoordinate> coordinates;
    if (!TerrainRgbTileMatrix::tilesForBounds(
            southDeg, westDeg, northDeg, eastDeg, zoom, &coordinates, kMaximumTiles)) {
        setError(QStringLiteral("INVALID_AOI_OR_TILE_LIMIT_EXCEEDED"));
        return false;
    }

    m_missionId = id;
    m_zoom = zoom;
    m_apiKey = apiKey.trimmed();
    m_cancelled = false;
    m_retryNotBeforeMs = 0;
    m_retryTimer.stop();
    m_completed.clear();
    m_decodedProfileTiles.clear();
    m_completedCount = 0;
    m_totalCount = coordinates.size();

    for (const auto &coordinate : coordinates) {
        const QString key = QStringLiteral("%1/%2/%3")
                                .arg(zoom).arg(coordinate.x).arg(coordinate.y);
        const QString path = cachePath(zoom, coordinate.x, coordinate.y);
        QImage decoded;
        if (validCachedTile(path, m_visualProfileRequested ? &decoded : nullptr)) {
            if (m_visualProfileRequested)
                m_decodedProfileTiles.insert(key, decoded);
            m_completed.append(QVariantMap{
                {QStringLiteral("zoom"), zoom},
                {QStringLiteral("x"), coordinate.x},
                {QStringLiteral("y"), coordinate.y},
                {QStringLiteral("cachePath"), path},
                {QStringLiteral("source"), QStringLiteral("MAPTILER_TERRAIN_RGB_V2")},
                {QStringLiteral("evidenceClass"), QStringLiteral("VISUAL_ONLY")},
                {QStringLiteral("verticalDatum"), QStringLiteral("UNKNOWN")},
                {QStringLiteral("accuracy"), QStringLiteral("UNKNOWN")}
            });
            ++m_completedCount;
        } else {
            m_queue.enqueue({coordinate.x, coordinate.y, 0});
        }
    }

    emit progressChanged();
    setError({});
    setState(QStringLiteral("ACQUIRING_VISUAL_CONTEXT"));
    if (m_queue.isEmpty()) {
        finishMissionIfComplete();
    } else {
        pump();
    }
    return true;
}


bool TerrainDataService::requestVisualProfileForRoute(
    const QVariantMap &routeSnapshot, int zoom, const QString &apiKey)
{
    const QVariantList waypoints = routeSnapshot.value(QStringLiteral("waypoints")).toList();
    const QString missionId = routeSnapshot.value(QStringLiteral("missionId")).toString().trimmed();
    const QString routeId = routeSnapshot.value(QStringLiteral("routeId")).toString().trimmed();
    if (missionId.isEmpty() || routeId.isEmpty() || waypoints.size() < 2
        || routeSnapshot.value(QStringLiteral("coordinateReferenceSystem")).toString()
               != QStringLiteral("EPSG:4326")) {
        setError(QStringLiteral("CANONICAL_ROUTE_SNAPSHOT_REQUIRED"));
        return false;
    }

    double south = 90.0;
    double north = -90.0;
    double minLon = 180.0;
    double maxLon = -180.0;
    for (const QVariant &value : waypoints) {
        const QVariantMap point = value.toMap();
        const double lat = point.value(QStringLiteral("latitudeDeg"),
                                       std::numeric_limits<double>::quiet_NaN()).toDouble();
        const double lon = point.value(QStringLiteral("longitudeDeg"),
                                       std::numeric_limits<double>::quiet_NaN()).toDouble();
        if (!std::isfinite(lat) || !std::isfinite(lon)
            || lat < -90.0 || lat > 90.0 || lon < -180.0 || lon > 180.0) {
            setError(QStringLiteral("ROUTE_WAYPOINT_COORDINATE_INVALID"));
            return false;
        }
        south = std::min(south, lat);
        north = std::max(north, lat);
        minLon = std::min(minLon, lon);
        maxLon = std::max(maxLon, lon);
    }

    double west = minLon;
    double east = maxLon;
    if (maxLon - minLon > 180.0) {
        west = maxLon;
        east = minLon;
    }
    const double meanLat = (south + north) * 0.5;
    const double latMargin = 0.002;
    const double lonMargin = std::min(5.0, 0.002 / std::max(0.087, std::cos(qDegreesToRadians(meanLat))));
    south = std::max(-85.0, south - latMargin);
    north = std::min(85.0, north + latMargin);
    west = std::max(-180.0, west - lonMargin);
    east = std::min(180.0, east + lonMargin);

    // Do not replace the in-flight route identity on a rejected busy request.
    if (!m_active.isEmpty() || !m_queue.isEmpty()) {
        setError(QStringLiteral("TERRAIN_ACQUISITION_ALREADY_ACTIVE"));
        return false;
    }
    ++m_profileGeneration;
    m_pendingRouteSnapshot = routeSnapshot;
    m_visualProfileRequested = true;
    if (!requestVisualContextTiles(missionId, south, west, north, east, zoom, apiKey)) {
        m_pendingRouteSnapshot.clear();
        m_visualProfileRequested = false;
        m_decodedProfileTiles.clear();
        return false;
    }
    return true;
}


void TerrainDataService::failVisualProfile(const QString &reason)
{
    if (!m_visualProfileRequested)
        return;
    const QString routeId = m_pendingRouteSnapshot.value(QStringLiteral("routeId")).toString();
    const QString routeVersion = m_pendingRouteSnapshot.value(QStringLiteral("routeVersion")).toString();
    m_visualProfileRequested = false;
    m_pendingRouteSnapshot.clear();
    m_decodedProfileTiles.clear();
    emit missionVisualProfileFailed(m_missionId, routeId, routeVersion, reason);
}

void TerrainDataService::pump()
{
    if (m_cancelled)
        return;
    const qint64 delay = m_retryNotBeforeMs - QDateTime::currentMSecsSinceEpoch();
    if (!m_queue.isEmpty() && delay > 0) {
        m_retryTimer.start(static_cast<int>(delay));
        return;
    }
    m_retryTimer.stop();
    while (!m_cancelled && m_active.size() < kMaximumConcurrent && !m_queue.isEmpty()) {
        const TileRequest tile = m_queue.dequeue();
        startTile(tile);
    }
    finishMissionIfComplete();
}

void TerrainDataService::startTile(const TileRequest &tile)
{
    QString urlError;
    const QUrl url = MapTilerTerrainRgbDecoder::buildTileUrl(
        m_zoom, tile.x, tile.y, m_apiKey, &urlError);
    if (!url.isValid()) {
        setError(QStringLiteral("TERRAIN_TILE_URL_INVALID"));
        setState(QStringLiteral("FAILED"));
        m_cancelled = true;
        m_apiKey.clear();
        m_queue.clear();
        for (auto *pending : m_active.keys())
            pending->abort();
        failVisualProfile(urlError);
        emit missionTilesFailed(m_missionId, urlError);
        return;
    }

    QNetworkRequest request(url);
    request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,
                         QNetworkRequest::NoLessSafeRedirectPolicy);
    request.setRawHeader("Accept", "image/webp");
    request.setRawHeader("User-Agent", terrainNativeUserAgent);
    QNetworkReply *reply = m_network.get(request);
    m_active.insert(reply, ActiveRequest{tile, {}});
    QTimer::singleShot(20000, reply, [this, reply]() {
        auto it = m_active.find(reply);
        if (it != m_active.end() && !reply->isFinished()) {
            it->timedOut = true;
            reply->abort();
        }
    });
    connect(reply, &QIODevice::readyRead, this, [this, reply]() {
        auto it = m_active.find(reply);
        if (it == m_active.end())
            return;
        const QByteArray chunk = reply->readAll();
        if (it->payload.size() + chunk.size() > kMaximumPayloadBytes) {
            it->oversized = true;
            reply->abort();
            return;
        }
        it->payload.append(chunk);
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply]() {
        finishTile(reply);
    });
}

void TerrainDataService::finishTile(QNetworkReply *reply)
{
    auto it = m_active.find(reply);
    if (it == m_active.end()) {
        reply->deleteLater();
        return;
    }
    ActiveRequest active = it.value();
    m_active.erase(it);
    const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
    const QByteArray tail = reply->readAll();
    if (active.payload.size() + tail.size() <= kMaximumPayloadBytes)
        active.payload.append(tail);
    else
        active.oversized = true;
    const auto networkError = reply->error();
    const auto contentType = reply->header(QNetworkRequest::ContentTypeHeader).toString()
        .section(QLatin1Char(';'), 0, 0).trimmed().toLower();
    const QString contentTypeClass = contentType.isEmpty() ? QStringLiteral("MISSING")
        : contentType == QStringLiteral("image/webp") ? QStringLiteral("WEBP")
        : QStringLiteral("OTHER");
    const bool transient = networkError == QNetworkReply::TimeoutError
        || networkError == QNetworkReply::TemporaryNetworkFailureError
        || networkError == QNetworkReply::RemoteHostClosedError
        || networkError == QNetworkReply::ConnectionRefusedError;
    const auto downloadFailure = terrainDownloadFailure(
        status, networkError != QNetworkReply::NoError, transient,
        active.timedOut, active.oversized, active.payload.isEmpty());
    const bool networkOk = downloadFailure.code == nullptr;
    reply->deleteLater();

    if (m_cancelled)
        return;

    QImage decoded;
    QString decodeError;
    if (networkOk && MapTilerTerrainRgbDecoder::decodeWebpTile(
            active.payload, &decoded, &decodeError)) {
        const QString path = cachePath(m_zoom, active.tile.x, active.tile.y);
        if (!QDir().mkpath(QFileInfo(path).absolutePath())) {
            setError(QStringLiteral("TERRAIN_CACHE_DIRECTORY_UNAVAILABLE"));
            setState(QStringLiteral("FAILED"));
            m_cancelled = true;
            m_apiKey.clear();
            m_queue.clear();
            for (auto *pending : m_active.keys())
                pending->abort();
            failVisualProfile(lastError());
            emit missionTilesFailed(m_missionId, lastError());
            return;
        }
        QSaveFile file(path);
        if (!file.open(QIODevice::WriteOnly)
            || file.write(active.payload) != active.payload.size()
            || !file.commit()) {
            setError(QStringLiteral("TERRAIN_CACHE_WRITE_FAILED"));
            setState(QStringLiteral("FAILED"));
            m_cancelled = true;
            m_apiKey.clear();
            m_queue.clear();
            for (auto *pending : m_active.keys())
                pending->abort();
            failVisualProfile(lastError());
            emit missionTilesFailed(m_missionId, lastError());
            return;
        }
        if (m_visualProfileRequested) {
            const QString tileKey = QStringLiteral("%1/%2/%3")
                .arg(m_zoom).arg(active.tile.x).arg(active.tile.y);
            m_decodedProfileTiles.insert(tileKey, decoded);
        }
        m_completed.append(QVariantMap{
            {QStringLiteral("zoom"), m_zoom},
            {QStringLiteral("x"), active.tile.x},
            {QStringLiteral("y"), active.tile.y},
            {QStringLiteral("cachePath"), path},
            {QStringLiteral("source"), QStringLiteral("MAPTILER_TERRAIN_RGB_V2")},
            {QStringLiteral("evidenceClass"), QStringLiteral("VISUAL_ONLY")},
            {QStringLiteral("verticalDatum"), QStringLiteral("UNKNOWN")},
            {QStringLiteral("accuracy"), QStringLiteral("UNKNOWN")}
        });
        ++m_completedCount;
        emit progressChanged();
    } else if (active.tile.retry < 1 && downloadFailure.retryable) {
        ++active.tile.retry;
        m_queue.enqueue(active.tile);
        // Back off across the terrain queue, including rate-limited responses.
        m_retryNotBeforeMs = QDateTime::currentMSecsSinceEpoch() + 2000;
    } else {
        const QString reason = networkOk
            ? QStringLiteral("TERRAIN_TILE_DECODE_FAILED: ") + decodeError
            : QString::fromLatin1(downloadFailure.code);
        // Never include a URL, query string, response body or credential.
        qWarning().noquote() << "DEM" << reason
            << "HTTP" << status << "network" << static_cast<int>(networkError)
            << "response" << contentTypeClass
            << "XYZ" << m_zoom << active.tile.x << active.tile.y;
        setError(reason + QStringLiteral(" [HTTP %1; NET %2; XYZ %3/%4/%5]")
            .arg(status).arg(static_cast<int>(networkError))
            .arg(m_zoom).arg(active.tile.x).arg(active.tile.y));
        setState(QStringLiteral("FAILED"));
        m_queue.clear();
        m_cancelled = true;
        m_apiKey.clear();
        for (auto *pending : m_active.keys())
            pending->abort();
        failVisualProfile(lastError());
        emit missionTilesFailed(m_missionId, lastError());
        return;
    }

    pump();
}

void TerrainDataService::finishMissionIfComplete()
{
    if (m_cancelled || !m_queue.isEmpty() || !m_active.isEmpty())
        return;
    if (m_totalCount <= 0 || m_completedCount != m_totalCount)
        return;
    emit missionTilesReady(m_missionId, m_completed);
    if (m_visualProfileRequested) {
        const QVariantMap route = m_pendingRouteSnapshot;
        const QHash<QString, QImage> decodedTiles = m_decodedProfileTiles;
        m_decodedProfileTiles.clear();
        const QString missionId = m_missionId;
        const quint64 generation = m_profileGeneration;
        const QString routeId = route.value(QStringLiteral("routeId")).toString();
        const QString routeVersion = route.value(QStringLiteral("routeVersion")).toString();
        const QString inputVersion = route.value(QStringLiteral("calculationInputVersion")).toString();
        m_visualProfileRequested = false;
        m_pendingRouteSnapshot.clear();
        setState(QStringLiteral("SAMPLING_VISUAL_PROFILE"));
        auto *watcher = new QFutureWatcher<QVariantMap>(this);
        connect(watcher, &QFutureWatcher<QVariantMap>::finished, this,
                [this, watcher, missionId, generation, routeId, routeVersion, inputVersion]() {
            const QVariantMap result = watcher->result();
            watcher->deleteLater();
            if (generation != m_profileGeneration || missionId != m_missionId)
                return;
            if (result.value(QStringLiteral("ok")).toBool()) {
                setState(QStringLiteral("VISUAL_PROFILE_READY"));
                emit missionVisualProfileReady(
                    missionId, routeId, routeVersion, inputVersion,
                    result.value(QStringLiteral("samples")).toList());
            } else {
                const QString reason = result.value(QStringLiteral("error")).toString();
                setState(QStringLiteral("VISUAL_PROFILE_FAILED"));
                emit missionVisualProfileFailed(missionId, routeId, routeVersion, reason);
            }
        });
        const int zoom = m_zoom;
        watcher->setFuture(QtConcurrent::run([route, decodedTiles, zoom]() {
            QVariantList samples;
            QString sampleError;
            const bool sampled = TerrainRgbRouteSampler::sampleRouteFromDecodedTiles(
                route, zoom, decodedTiles, &samples, &sampleError, 15.0);
            return QVariantMap{
                {QStringLiteral("ok"), sampled},
                {QStringLiteral("samples"), samples},
                {QStringLiteral("error"), sampleError}
            };
        }));
    } else {
        m_decodedProfileTiles.clear();
        setState(QStringLiteral("VISUAL_CONTEXT_READY"));
    }
    m_apiKey.clear();
}

void TerrainDataService::cancelMission(const QString &missionId)
{
    if (missionId.trimmed().isEmpty() || missionId.trimmed() != m_missionId)
        return;
    m_cancelled = true;
    m_retryTimer.stop();
    ++m_profileGeneration;
    m_visualProfileRequested = false;
    m_pendingRouteSnapshot.clear();
    m_decodedProfileTiles.clear();
    m_queue.clear();
    for (auto *reply : m_active.keys())
        reply->abort();
    m_active.clear();
    m_apiKey.clear();
    setState(QStringLiteral("CANCELLED"));
    emit missionCancelled(m_missionId);
}
