#include "SilTransitService.h"
#include "TerrainDataService.h"
#include "TerrainDownloadPolicy.h"
#include "TerrainRgbRouteSampler.h"
#include "sil_transit.hpp"

#include <QFutureWatcher>
#include <QNetworkReply>
#include <QNetworkRequest>
#include <QUrlQuery>
#include <QtConcurrent>
#include <limits>

namespace {
using namespace bluesky::planning;
constexpr int maxTileBytes=2*1024*1024;
constexpr int maxJobBytes=16*1024*1024;

QVariantMap encodeLeg(const TransitLeg &leg) {
    QVariantList points;
    for (const auto &p:leg.points)
        points.append(QVariantMap{{"latitudeDeg",p.point.latitude_deg},{"longitudeDeg",p.point.longitude_deg},
                                 {"elevationM",p.elevation_m},{"groundM",p.ground_m},
                                 {"distanceM",p.distance_m},{"elapsedS",p.elapsed_s}});
    return {{"points",points},{"transitionAglM",leg.transition_agl_m},
            {"raisedForBuildings",leg.raised_for_buildings},
            {"distanceM",leg.points.back().distance_m},{"durationS",leg.points.back().elapsed_s}};
}

using Payloads=std::vector<std::pair<BuildingTile,QByteArray>>;
QVariantMap calculate(const SilTransitInput &in,const QVariantList &manifest,const Payloads &payloads) {
    QHash<QString,QImage> images;
    if (!TerrainRgbRouteSampler::loadVisualTiles(manifest,14,images))
        return {{"status","DEM_DECODE_FAILED"}};
    std::vector<TransitTile> tiles;
    for (const auto &[id,bytes]:payloads) {
        auto data=MapTilerBuildingsDecoder::decode(id,{bytes.constData(),size_t(bytes.size())});
        if (!data.decoded) return {{"status","BUILDINGS_DECODE_FAILED"}};
        if (!data.building_layer_present) return {{"status","BUILDINGS_GAP"}};
        tiles.push_back({id,std::move(data)});
    }
    auto plan=planSilTransit(in,[&](TransitBox box)->std::optional<TransitGround>{
        TransitGround g{};
        if (!TerrainRgbRouteSampler::visualRange(images,14,box.south,box.west,box.north,box.east,g.low,g.high))
            return std::nullopt;
        return g;
    },tiles);
    if (!plan.error.empty()) return {{"status",QString::fromStdString(plan.error)}};
    return {{"status","CANDIDATE"},{"evidenceClass","VISUAL_ONLY"},
            {"departure",encodeLeg(plan.departure)},{"recovery",encodeLeg(plan.recovery)}};
}

// Independent of viewport and canonical terrain requests. Destruction cancels
// pending replies. Worker jobs capture only data, never UI objects or credentials.
class TransitJob final: public QObject {
public:
    explicit TransitJob(QObject *parent):QObject(parent) {}
    std::function<void(QVariantMap)> complete;
    void start(const QVariantMap &input,const QString &key) {
        auto number=[&](const char *field) {
            bool ok=false;
            double value=input.value(QString::fromLatin1(field)).toDouble(&ok);
            return ok ? value : std::numeric_limits<double>::quiet_NaN();
        };
        in={{number("padLat"),number("padLon")},{number("firstLat"),number("firstLon")},
            {number("lastLat"),number("lastLon")},number("firstZ"),number("lastZ"),
            number("clearance"),number("ceiling"),number("speed"),number("climb"),
            number("descent"),number("acceleration")};
        coverage=transitCoverage(in);
        if (coverage.tiles.empty()) return fail("AREA_LIMIT");
        credential=key.trimmed();
        if (credential.isEmpty()) return fail("KEY_MISSING");
        QTimer::singleShot(60000,this,[this]{fail("TIMEOUT");});
        connect(&dem,&TerrainDataService::missionTilesFailed,this,
                [this](const QString &,const QString &){fail("DEM_DOWNLOAD_FAILED");});
        connect(&dem,&TerrainDataService::missionTilesReady,this,
                [this](const QString &,const QVariantList &files){manifest=files;next();});
        auto b=coverage.dem_bounds;
        if (!dem.requestVisualContextTiles("SIL-TRANSIT",b.south,b.west,b.north,b.east,14,credential))
            fail("DEM_REQUEST_REJECTED");
    }
private:
    void fail(const QString &reason) { complete({{"status",reason}}); }
    void next() {
        if (payloads.size()==coverage.tiles.size()) {
            auto *watcher=new QFutureWatcher<QVariantMap>(this);
            connect(watcher,&QFutureWatcher<QVariantMap>::finished,this,[this,watcher]{
                complete(watcher->result());
            });
            watcher->setFuture(QtConcurrent::run([spec=in,files=manifest,data=std::move(payloads)] {
                return calculate(spec,files,data);
            }));
            return;
        }
        const auto t=coverage.tiles[payloads.size()];
        QUrl url(QStringLiteral("https://api.maptiler.com/tiles/buildings/%1/%2/%3.pbf")
                     .arg(t.zoom).arg(t.x).arg(t.y));
        QUrlQuery query;
        query.addQueryItem("key",credential);
        url.setQuery(query);
        QNetworkRequest request(url);
        request.setRawHeader("User-Agent",terrainNativeUserAgent);
        request.setAttribute(QNetworkRequest::RedirectPolicyAttribute,QNetworkRequest::ManualRedirectPolicy);
        request.setTransferTimeout(15000);
        auto *reply=network.get(request);
        reply->setReadBufferSize(maxTileBytes+1);
        connect(reply,&QNetworkReply::readyRead,this,[reply]{
            if (reply->bytesAvailable()>maxTileBytes) reply->abort();
        });
        connect(reply,&QNetworkReply::finished,this,[this,reply,t] {
            reply->deleteLater();
            int http=reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
            if (http!=200 || reply->error()!=QNetworkReply::NoError)
                return fail(http ? QStringLiteral("BUILDINGS_HTTP_%1").arg(http) : QStringLiteral("BUILDINGS_NETWORK"));
            auto bytes=reply->read(maxTileBytes+1);
            if (bytes.isEmpty() || bytes.size()>maxTileBytes || bytes.size()>maxJobBytes-total)
                return fail("BUILDINGS_PAYLOAD");
            total+=int(bytes.size());
            payloads.emplace_back(t,std::move(bytes));
            next();
        });
    }
    TerrainDataService dem;
    QNetworkAccessManager network;
    QString credential;
    SilTransitInput in;
    TransitCoverage coverage;
    Payloads payloads;
    QVariantList manifest;
    int total=0;
};
}

void SilTransitService::request(const QVariantMap &input,const QString &apiKey) {
    if (m_job) m_job->deleteLater();
    m_job=nullptr;
    const auto key=input.value("key").toString();
    if (key.isEmpty()) {
        m_result.clear();
        emit resultChanged();
        return;
    }
    auto *job=new TransitJob(this);
    m_job=job;
    job->complete=[this,job,key](QVariantMap result) {
        if (job!=m_job) return;
        m_job=nullptr;
        job->deleteLater();
        result.insert("key",key);
        m_result=std::move(result);
        emit resultChanged();
    };
    m_result={{"key",key},{"status","LOADING"}};
    emit resultChanged();
    job->start(input,apiKey);
}
