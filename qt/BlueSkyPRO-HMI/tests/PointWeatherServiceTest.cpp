#include "PointWeatherService.h"

#include <QBuffer>
#include <QCoreApplication>
#include <QDebug>
#include <QJsonDocument>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QUrlQuery>

namespace {
// Deterministic replies through the actual request/parse/state path, no sockets.
class Reply final : public QNetworkReply
{
public:
    Reply(const QNetworkRequest &request, QObject *parent) : QNetworkReply(parent)
    {
        setRequest(request);
        setUrl(request.url());
        open(QIODevice::ReadOnly | QIODevice::Unbuffered);
    }
    void abort() override { aborted = true; }
    qint64 bytesAvailable() const override { return body.bytesAvailable() + QNetworkReply::bytesAvailable(); }
    void respond(const QByteArray &bytes, int status = 200)
    {
        body.setData(bytes);
        body.open(QIODevice::ReadOnly);
        setAttribute(QNetworkRequest::HttpStatusCodeAttribute, status);
        emit readyRead();
        setFinished(true);
        emit finished();
    }
    bool aborted = false;
private:
    qint64 readData(char *data, qint64 size) override { return body.read(data, size); }
    QBuffer body;
};

class Network final : public QNetworkAccessManager
{
public:
    Reply *last = nullptr;
    int count = 0;
    QNetworkReply *createRequest(Operation operation, const QNetworkRequest &request, QIODevice *) override
    {
        if (operation != GetOperation) qFatal("Expected GET");
        ++count;
        return last = new Reply(request, this);
    }
};

QByteArray sample(int ageSeconds = 120)
{
    QByteArray json = R"({
        "latitude":52.5126,"longitude":13.4195,"utc_offset_seconds":0,
        "current_units":{"time":"iso8601","interval":"seconds","temperature_2m":"°C",
            "relative_humidity_2m":"%","precipitation":"mm","weather_code":"wmo code",
            "cloud_cover":"%","pressure_msl":"hPa","wind_speed_10m":"m/s",
            "wind_direction_10m":"°","wind_gusts_10m":"m/s","visibility":"m"},
        "current":{"time":"STAMP","interval":900,"temperature_2m":-3.2,
            "relative_humidity_2m":84,"precipitation":0,"weather_code":0,"cloud_cover":17,
            "pressure_msl":998,"wind_speed_10m":4.1,"wind_direction_10m":151,
            "wind_gusts_10m":7,"visibility":null}})";
    return json.replace("STAMP", QDateTime::currentDateTimeUtc().addSecs(-ageSeconds)
                                     .toString("yyyy-MM-dd'T'HH:mm").toLatin1());
}
}

#define CHECK(condition) do { if (!(condition)) qFatal("Line %d: %s", __LINE__, #condition); } while (false)

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    constexpr double lat = 52.52, lon = 13.41;
    if (app.arguments().contains("--live")) {
        PointWeatherService live;
        QObject::connect(&live, &PointWeatherService::stateChanged, &app, [&] {
            if (live.state() == "LOADING") return;
            qInfo().noquote() << live.state() << live.lastError()
                              << QJsonDocument::fromVariant(live.result()).toJson(QJsonDocument::Compact);
            app.exit(live.state() == "READY" ? 0 : 1);
        });
        QTimer::singleShot(0, &live, [&] { live.request(lat, lon); });
        return app.exec();
    }

    Network network;
    PointWeatherService service(nullptr, &network);
    CHECK(service.state() == "IDLE");
    CHECK(!service.request(91, lon) && !service.request(lat, -181) && !service.request(qQNaN(), lon));
    CHECK(network.count == 0 && service.state() == "ERROR");
    CHECK(service.request(lat, lon) && service.request(lat, lon));
    CHECK(service.state() == "LOADING" && network.count == 1);
    const auto request = network.last->request();
    const QUrlQuery query(request.url());
    CHECK(request.url().scheme() == "https" && request.url().host() == "api.open-meteo.com");
    CHECK(request.attribute(QNetworkRequest::RedirectPolicyAttribute).toInt() == QNetworkRequest::SameOriginRedirectPolicy);
    CHECK(query.queryItemValue("wind_speed_unit") == "ms" && query.queryItemValue("timezone") == "UTC");
    CHECK(query.queryItemValue("current").contains("visibility") && !query.hasQueryItem("hourly"));
    network.last->respond(sample());
    const auto result = service.result();
    CHECK(service.state() == "READY" && service.lastError().isEmpty());
    CHECK(result.value("latitude").toDouble() == lat && result.value("modelLatitude").toDouble() == 52.5126);
    CHECK(result.value("temperatureC").toDouble() == -3.2 && result.value("windSpeedMps").toDouble() == 4.1);
    CHECK(result.contains("precipitationMm") && result.value("precipitationMm").toDouble() == 0);
    CHECK(!result.contains("visibilityM") && result.value("pressureHpa").toDouble() == 998);
    CHECK(result.value("validUtc").toString().endsWith('Z') && result.value("retrievedUtc").toString().endsWith('Z'));
    CHECK(result.value("payloadSha256").toString().size() == 64 && result.value("provider") == "Open-Meteo");
    CHECK(service.request(lat, lon) && network.count == 1);

    CHECK(service.request(lat + 2, lon) && service.result().isEmpty());
    Reply *superseded = network.last;
    CHECK(service.request(lat, lon) && superseded->aborted);
    superseded->respond(sample());
    CHECK(service.state() == "LOADING" && service.result().isEmpty());
    network.last->respond(sample(1200));
    CHECK(service.state() == "STALE" && service.result().isEmpty());

    for (const QByteArray &body : {sample(-300), sample().replace("m/s", "km/h"),
             sample().replace(":84", ":110"), sample().replace("52.5126", "15.0"),
             sample().replace("900", "3600"), QByteArray("invalid"), QByteArray(70000, 'x')}) {
        CHECK(service.request(lat, lon));
        network.last->respond(body);
        CHECK(service.state() == "ERROR" && !service.lastError().isEmpty() && service.result().isEmpty());
    }
    CHECK(service.request(lat, lon));
    network.last->respond(sample(), 429);
    CHECK(service.state() == "ERROR" && service.lastError().contains("429"));
    CHECK(service.request(lat, lon));
    service.clear();
    CHECK(network.last->aborted);
    network.last->respond(sample());
    CHECK(service.state() == "IDLE" && service.result().isEmpty() && service.lastError().isEmpty());
    return 0;
}
