#include "PointWeatherService.h"

#include <QCryptographicHash>
#include <QJsonDocument>
#include <QJsonObject>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QUrlQuery>

#include <cmath>

namespace {
constexpr int maxBytes = 64 * 1024;
constexpr int intervalSeconds = 900;
constexpr int clockSkewSeconds = 90;

struct Field {
    const char *source;
    const char *key;
    const char *unit;
    double minimum, maximum;
};

constexpr Field fields[] = {
    {"temperature_2m", "temperatureC", "°C", -120, 80},
    {"relative_humidity_2m", "humidityPct", "%", 0, 100},
    {"precipitation", "precipitationMm", "mm", 0, 1000},
    {"wind_speed_10m", "windSpeedMps", "m/s", 0, 200},
    {"wind_direction_10m", "windDirectionDeg", "°", 0, 360},
    {"wind_gusts_10m", "windGustMps", "m/s", 0, 200},
    {"cloud_cover", "cloudCoverPct", "%", 0, 100},
    {"pressure_msl", "pressureHpa", "hPa", 800, 1200},
    {"visibility", "visibilityM", "m", 0, 1000000},
    {"weather_code", "weatherCode", "wmo code", 0, 99}
};

bool validPoint(double lat, double lon)
{
    return std::isfinite(lat) && std::isfinite(lon) && std::abs(lat) <= 90 && std::abs(lon) <= 180;
}

QUrl pointUrl(double lat, double lon)
{
    QStringList names;
    for (const auto &field : fields)
        names << QString::fromLatin1(field.source);
    QUrl url(QStringLiteral("https://api.open-meteo.com/v1/forecast"));
    QUrlQuery query;
    query.addQueryItem("latitude", QString::number(lat, 'f', 7));
    query.addQueryItem("longitude", QString::number(lon, 'f', 7));
    query.addQueryItem("current", names.join(','));
    query.addQueryItem("wind_speed_unit", "ms");
    query.addQueryItem("temperature_unit", "celsius");
    query.addQueryItem("precipitation_unit", "mm");
    query.addQueryItem("forecast_days", "1");
    query.addQueryItem("timezone", "UTC");
    url.setQuery(query);
    return url;
}
}

PointWeatherService::PointWeatherService(QObject *parent, QNetworkAccessManager *network)
    : QObject(parent), m_network(network ? network : new QNetworkAccessManager(this))
{
    m_timer.setSingleShot(true);
    m_timer.setTimerType(Qt::PreciseTimer);
    connect(&m_timer, &QTimer::timeout, this, [this] {
        if (m_state == "LOADING") {
            stop();
            publish("ERROR", QStringLiteral("Время ожидания ответа истекло"));
        } else if (m_state == "READY") {
            publish("STALE", QStringLiteral("Данные устарели. Обновите погоду."));
        }
    });
}

PointWeatherService::~PointWeatherService()
{
    stop();
}

void PointWeatherService::stop()
{
    m_timer.stop();
    if (m_reply) {
        m_reply->disconnect(this);
        m_reply->abort();
        m_reply->deleteLater();
        m_reply = nullptr;
    }
}

void PointWeatherService::clear()
{
    stop();
    publish("IDLE");
}

void PointWeatherService::publish(const QString &state, const QString &error, const QVariantMap &result)
{
    const bool newState = m_state != state;
    const bool newError = m_error != error;
    const bool newResult = m_result != result;
    m_state = state;
    m_error = error;
    m_result = result;
    if (newResult) emit resultChanged();
    if (newError) emit lastErrorChanged();
    if (newState) emit stateChanged();
}

bool PointWeatherService::request(double latitude, double longitude)
{
    if (latitude == m_latitude && longitude == m_longitude) {
        if (m_reply) return true;
        const auto age = m_validUtc.secsTo(QDateTime::currentDateTimeUtc());
        if (m_state == "READY" && age >= 0 && age < intervalSeconds) return true;
    }
    stop();
    if (!validPoint(latitude, longitude)) {
        publish("ERROR", QStringLiteral("Недопустимые координаты"));
        return false;
    }
    m_latitude = latitude;
    m_longitude = longitude;
    QNetworkRequest req(pointUrl(latitude, longitude));
    req.setAttribute(QNetworkRequest::RedirectPolicyAttribute, QNetworkRequest::SameOriginRedirectPolicy);
    req.setMaximumRedirectsAllowed(2);
    req.setRawHeader("Accept", "application/json");
    QNetworkReply *reply = m_network->get(req);
    m_reply = reply;
    reply->setReadBufferSize(maxBytes + 1);
    connect(reply, &QNetworkReply::readyRead, this, [this, reply] {
        if (reply == m_reply && reply->bytesAvailable() > maxBytes) {
            stop();
            publish("ERROR", QStringLiteral("Слишком большой ответ метеосервиса"));
        }
    });
    connect(reply, &QNetworkReply::finished, this, [this, reply] {
        if (reply != m_reply) return;
        m_timer.stop();
        m_reply = nullptr;
        reply->deleteLater();
        const int status = reply->attribute(QNetworkRequest::HttpStatusCodeAttribute).toInt();
        if (status && status != 200)
            publish("ERROR", QStringLiteral("Метеосервис вернул HTTP %1").arg(status));
        else if (reply->error() != QNetworkReply::NoError || status != 200)
            publish("ERROR", QStringLiteral("Ошибка соединения с метеосервисом"));
        else
            accept(reply->read(maxBytes + 1));
    });
    m_timer.start(15000);
    publish("LOADING");
    return true;
}

void PointWeatherService::accept(const QByteArray &body)
{
    const auto root = QJsonDocument::fromJson(body).object();
    const auto current = root.value("current").toObject();
    const auto units = root.value("current_units").toObject();
    const double lat = root.value("latitude").toDouble(999);
    const double lon = root.value("longitude").toDouble(999);
    const auto stamp = current.value("time").toString();
    const auto valid = QDateTime::fromString(stamp + "Z", Qt::ISODate);
    const auto now = QDateTime::currentDateTimeUtc();
    // Open-Meteo returns the model cell, which can differ from the requested point.
    if (body.size() > maxBytes || root.value("error").toBool() || !validPoint(lat, lon)
        || std::abs(lat - m_latitude) > 1 || std::abs(std::remainder(lon - m_longitude, 360.0)) > 1
        || root.value("utc_offset_seconds").toDouble(1) != 0
        || units.value("time").toString() != "iso8601" || units.value("interval").toString() != "seconds"
        || current.value("interval").toDouble() != intervalSeconds
        || !valid.isValid() || valid.toString("yyyy-MM-dd'T'HH:mm") != stamp
        || valid > now.addSecs(clockSkewSeconds)) {
        publish("ERROR", QStringLiteral("Неверный ответ метеосервиса, координаты или время UTC"));
        return;
    }
    const auto remaining = now.msecsTo(valid.addSecs(intervalSeconds + clockSkewSeconds));
    if (remaining <= 0) {
        publish("STALE", QStringLiteral("Источник вернул устаревшие данные"));
        return;
    }

    QVariantMap result;
    for (const auto &field : fields) {
        const auto key = QString::fromLatin1(field.source);
        const auto value = current.value(key);
        if (value.isNull() || value.isUndefined()) continue; // Unavailable, never calm/zero.
        const double number = value.toDouble();
        if (!value.isDouble() || !std::isfinite(number) || number < field.minimum || number > field.maximum
            || (key == "weather_code" && std::trunc(number) != number)
            || units.value(key).toString() != QString::fromUtf8(field.unit)) {
            publish("ERROR", QStringLiteral("Неверное значение или единица измерения %1").arg(key));
            return;
        }
        result.insert(QString::fromLatin1(field.key), number);
    }
    if (result.isEmpty()) {
        publish("ERROR", QStringLiteral("В ответе нет метеоданных"));
        return;
    }
    result.insert("provider", QStringLiteral("Open-Meteo"));
    result.insert("latitude", m_latitude);
    result.insert("longitude", m_longitude);
    result.insert("modelLatitude", lat);
    result.insert("modelLongitude", lon);
    result.insert("validUtc", valid.toString(Qt::ISODate));
    result.insert("retrievedUtc", now.toString(Qt::ISODate));
    result.insert("intervalSeconds", intervalSeconds);
    result.insert("payloadSha256", QString::fromLatin1(QCryptographicHash::hash(body, QCryptographicHash::Sha256).toHex()));
    m_validUtc = valid;
    m_timer.start(int(remaining));
    publish("READY", {}, result);
}
