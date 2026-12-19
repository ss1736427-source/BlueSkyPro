#include "WeatherDataService.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QJsonDocument>
#include <QStandardPaths>
#include <QTemporaryDir>
#include <QUrlQuery>

#include <cassert>

static void testMissionWindProducts(const QByteArray &grib)
{
    // Isolate the cache under a temporary application name, without a network request.
    const QString originalName = QCoreApplication::applicationName();
    QTemporaryDir sandbox(QDir(QStandardPaths::writableLocation(QStandardPaths::AppLocalDataLocation))
                              .filePath(QStringLiteral("wind-XXXXXX")));
    assert(sandbox.isValid());
    QCoreApplication::setApplicationName(originalName + "/" + QDir(sandbox.path()).dirName());
    WeatherDataService service;
    QCoreApplication::setApplicationName(originalName);
    assert(service.cacheDirectory().startsWith(sandbox.path() + "/"));

    const auto now = QDateTime::currentDateTimeUtc();
    const QDateTime cycle(now.date().addDays(-1), QTime(18, 0), Qt::UTC);
    const auto start = cycle.addSecs(6 * 3600 + 60).toString(Qt::ISODate);
    const auto end = cycle.addSecs(7 * 3600).toString(Qt::ISODate);
    const QVariantMap plan{
        {"status", "READY"}, {"selected_cycle_utc", cycle.toString(Qt::ISODate)},
        {"availability_checked_at_utc", now.toString(Qt::ISODateWithMs)},
        {"mission_start_utc", start}, {"mission_end_utc", end},
        {"forecast_lead_hours", QVariantList{6, 7}}
    };
    const QStringList levels{"10", "50", "80"};
    const QVariantMap coverage{
        {"validFromUtc", start}, {"validToUtc", end},
        {"bounds", QVariantMap{{"westDeg", 96.0}, {"southDeg", 5.0},
                               {"eastDeg", 100.0}, {"northDeg", 10.0}}},
        {"requiredAltitudesAglM", QVariantList{10.0, 65.0}}, {"providerLevelsAglM", levels}
    };
    auto invalid = plan;
    invalid["forecast_lead_hours"] = QVariantList{6};
    assert(!service.requestWindProducts(invalid, coverage));
    assert(service.state() == "BLOCKED");
    invalid = plan;
    invalid["selected_cycle_utc"] = cycle.addSecs(60).toString(Qt::ISODate);
    assert(!service.requestWindProducts(invalid, coverage));
    invalid = plan;
    invalid["availability_checked_at_utc"] = now.addSecs(-601).toString(Qt::ISODateWithMs);
    assert(!service.requestWindProducts(invalid, coverage));
    invalid = coverage;
    invalid["validFromUtc"] = end;
    assert(!service.requestWindProducts(plan, invalid));
    invalid = coverage;
    invalid["providerLevelsAglM"] = QStringList{"10", "50"};
    assert(!service.requestWindProducts(plan, invalid));
    invalid = coverage;
    for (const double unsupported : {5.0, 200.0, 1000.0}) {
        invalid["requiredAltitudesAglM"] = QVariantList{unsupported};
        assert(!service.requestWindProducts(plan, invalid));
        assert(service.lastError().contains("NO_ELIGIBLE_WIND_PROVIDER"));
    }
    invalid = coverage;
    auto bounds = coverage.value("bounds").toMap();
    bounds["eastDeg"] = 126.0;
    invalid["bounds"] = bounds;
    assert(!service.requestWindProducts(plan, invalid));
    assert(service.lastError().contains("MARGIN_EXCEEDS"));
    bounds.remove("southDeg");
    invalid["bounds"] = bounds;
    assert(!service.requestWindProducts(plan, invalid));

    // The one-cell margin, selected hours and UTC day rollover must exactly
    // match the immutable cache identities for this two-product acquisition.
    const auto date = cycle.date().toString("yyyyMMdd");
    const QDir directory(QDir(service.cacheDirectory()).filePath(date + "/18"));
    assert(directory.mkpath("."));
    for (const int hour : {6, 7}) {
        const auto url = WeatherDataService::buildRequestUrl(
            date, "18", hour, 95.75, 4.75, 100.25, 10.25, levels);
        const auto key = QCryptographicHash::hash(url.toEncoded(), QCryptographicHash::Sha256).toHex();
        const auto name = QStringLiteral("gfs_f00%1_%2.grib2").arg(hour).arg(QString::fromLatin1(key.left(16)));
        QFile file(directory.filePath(name));
        assert(file.open(QIODevice::WriteOnly));
        assert(file.write(grib) == grib.size());
        file.close();
        const QJsonObject metadata{
            {"cache_schema_version", 1}, {"request_url", url.toString()},
            {"model_run_utc", cycle.toString(Qt::ISODate)}, {"forecast_hour", hour},
            {"forecast_valid_time_utc", cycle.addSecs(hour * 3600).toString(Qt::ISODate)},
            {"bytes", static_cast<int>(grib.size())}, {"file", name},
            {"sha256", QString::fromLatin1(QCryptographicHash::hash(grib, QCryptographicHash::Sha256).toHex())}
        };
        QFile manifest(file.fileName() + ".manifest.json");
        assert(manifest.open(QIODevice::WriteOnly));
        assert(manifest.write(QJsonDocument(metadata).toJson()) > 0);
    }
    QVariantList manifests;
    QObject::connect(&service, &WeatherDataService::forecastBatchReady,
                     [&manifests](const QStringList &, const QVariantList &batch) { manifests = batch; });
    assert(service.requestWindProducts(plan, coverage));
    QCoreApplication::processEvents();
    assert(service.state() == "BATCH_READY" && manifests.size() == 2);
    assert(manifests.first().toMap().value("forecast_hour").toInt() == 6);
    assert(manifests.last().toMap().value("forecast_valid_time_utc").toString() == end);
}

int main(int argc, char *argv[])
{
    QCoreApplication app(argc, argv);
    QStandardPaths::setTestModeEnabled(true);
    QCoreApplication::setOrganizationName(QStringLiteral("BlueSky PRO Test"));
    QCoreApplication::setApplicationName(QStringLiteral("WeatherDataServiceTest"));
    WeatherDataService batchService;
    assert(!batchService.requestWindSubsetBatch(
        QStringLiteral("20261107"), QStringLiteral("12"), QVariantList{},
        96.0, 5.0, 100.0, 10.0, {QStringLiteral("50")}));
    assert(!batchService.requestWindSubsetBatch(
        QStringLiteral("20261107"), QStringLiteral("12"), QVariantList{6, 6},
        96.0, 5.0, 100.0, 10.0, {QStringLiteral("50")}));
    assert(!batchService.requestWindSubsetBatch(
        QStringLiteral("20261107"), QStringLiteral("12"), QVariantList{6, 121},
        96.0, 5.0, 100.0, 10.0, {QStringLiteral("50")}));
    assert(!batchService.requestWindSubsetBatch(
        QStringLiteral("20261107"), QStringLiteral("12"), QVariantList{6.5},
        96.0, 5.0, 100.0, 10.0, {QStringLiteral("50")}));

    QString error;
    const QUrl url = WeatherDataService::buildRequestUrl(
        QStringLiteral("20261107"), QStringLiteral("12"), 6,
        96.0, 5.0, 100.0, 10.0,
        {QStringLiteral("20"), QStringLiteral("10"), QStringLiteral("50"), QStringLiteral("100")},
        &error);
    assert(url.isValid());
    assert(error.isEmpty());
    assert(url.host() == QStringLiteral("nomads.ncep.noaa.gov"));
    const QUrlQuery query(url);
    assert(query.queryItemValue(QStringLiteral("file")) == QStringLiteral("gfs.t12z.pgrb2.0p25.f006"));
    assert(query.queryItemValue(QStringLiteral("var_UGRD")) == QStringLiteral("on"));
    assert(query.queryItemValue(QStringLiteral("var_VGRD")) == QStringLiteral("on"));
    assert(query.queryItemValue(QStringLiteral("lev_20_m_above_ground")) == QStringLiteral("on"));
    assert(query.queryItemValue(QStringLiteral("lev_10_m_above_ground")) == QStringLiteral("on"));
    assert(query.queryItemValue(QStringLiteral("lev_50_m_above_ground")) == QStringLiteral("on"));
    assert(query.queryItemValue(QStringLiteral("lev_100_m_above_ground")) == QStringLiteral("on"));
    assert(query.queryItemValue(QStringLiteral("dir")) == QStringLiteral("/gfs.20261107/12/atmos"));

    // Parameter order must not create duplicate downloads for the same forecast subset.
    const QUrl sameRequestUrl = WeatherDataService::buildRequestUrl(
        QStringLiteral("20261107"), QStringLiteral("12"), 6,
        96.0, 5.0, 100.0, 10.0,
        {QStringLiteral("100"), QStringLiteral("10"), QStringLiteral("50"), QStringLiteral("20")});
    assert(WeatherDataService::isSameRequestIdentity(url, sameRequestUrl));
    const QUrl differentRequestUrl = WeatherDataService::buildRequestUrl(
        QStringLiteral("20261107"), QStringLiteral("12"), 6,
        97.0, 5.0, 100.0, 10.0, {QStringLiteral("10"), QStringLiteral("50"), QStringLiteral("100"), QStringLiteral("20")});
    assert(!WeatherDataService::isSameRequestIdentity(url, differentRequestUrl));
    assert(!WeatherDataService::isSameRequestIdentity(QUrl(), url));

    error.clear();
    assert(WeatherDataService::buildRequestUrl(
        QStringLiteral("20261107"), QStringLiteral("12"), 121,
        96.0, 5.0, 100.0, 10.0, {QStringLiteral("50")}, &error).isEmpty());
    assert(!error.isEmpty());

    error.clear();
    assert(WeatherDataService::buildRequestUrl(
        QStringLiteral("20261107"), QStringLiteral("12"), 6,
        96.0, 5.0, 100.0, 10.0, {QStringLiteral("200")}, &error).isEmpty());
    assert(!error.isEmpty());

    for (const QString &level : QStringList{"2", "1000", "4000"}) {
        assert(WeatherDataService::buildRequestUrl(
            "20261107", "12", 6, 96.0, 5.0, 100.0, 10.0, {level}, &error).isEmpty());
    }

    QTemporaryDir temp;
    assert(temp.isValid());
    const QString validPath = temp.filePath(QStringLiteral("valid.grib2"));
    QFile valid(validPath);
    assert(valid.open(QIODevice::WriteOnly));
    valid.write(QByteArrayLiteral("GRIB") + QByteArray(3, char(0)) + QByteArray(1, char(2))
                + QByteArrayLiteral("payload0") + QByteArrayLiteral("7777"));
    valid.close();
    assert(WeatherDataService::isValidGrib2File(validPath));

    const QString manifestPath = temp.filePath(QStringLiteral("valid.manifest.json"));
    QFile manifestFile(manifestPath);
    assert(manifestFile.open(QIODevice::WriteOnly));
    const QByteArray validBytes = [&]() {
        QFile input(validPath);
        assert(input.open(QIODevice::ReadOnly));
        return input.readAll();
    }();
    const QString validHash = QString::fromLatin1(
        QCryptographicHash::hash(validBytes, QCryptographicHash::Sha256).toHex());
    testMissionWindProducts(validBytes);
    const QByteArray manifest = QStringLiteral(
        R"({"cache_schema_version":1,"request_url":"https://example.test/gfs","model_run_utc":"2026-11-07T12:00:00Z","forecast_hour":6,"forecast_valid_time_utc":"2026-11-07T18:00:00Z","bytes":%1,"sha256":"%2","file":"valid.grib2"})")
        .arg(validBytes.size()).arg(validHash).toUtf8();
    manifestFile.write(manifest);
    manifestFile.close();
    assert(WeatherDataService::isReusableCacheEntry(
        validPath, manifestPath, QStringLiteral("https://example.test/gfs"),
        QStringLiteral("2026-11-07T12:00:00Z"), 6, &error));
    assert(error.isEmpty());
    assert(!WeatherDataService::isReusableCacheEntry(
        validPath, manifestPath, QStringLiteral("https://example.test/gfs"),
        QStringLiteral("2026-11-07T12:00:00Z"), 9, &error));
    assert(!error.isEmpty());

    // Same URL and forecast lead are not sufficient if the cached bytes were altered.
    QFile tampered(validPath);
    assert(tampered.open(QIODevice::ReadWrite));
    assert(tampered.seek(8));
    tampered.write("X");
    tampered.close();
    assert(!WeatherDataService::isReusableCacheEntry(
        validPath, manifestPath, QStringLiteral("https://example.test/gfs"),
        QStringLiteral("2026-11-07T12:00:00Z"), 6, &error));

    const QString invalidPath = temp.filePath(QStringLiteral("invalid.grib2"));
    QFile invalid(invalidPath);
    assert(invalid.open(QIODevice::WriteOnly));
    invalid.write(QByteArrayLiteral("<html>error</html>"));
    invalid.close();
    assert(!WeatherDataService::isValidGrib2File(invalidPath));

    return 0;
}
