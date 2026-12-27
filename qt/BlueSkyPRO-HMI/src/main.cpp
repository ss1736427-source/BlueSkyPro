#include <QtWebEngineQuick/QtWebEngineQuick>
#include <QWebEngineUrlScheme>
#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QGuiApplication>
#include <QFont>
#include <QMutex>
#include <QMutexLocker>
#include <QLoggingCategory>
#include <QQmlContext>
#include <QQmlError>

#include "PlanningBridge.h"
#include "Mt01MappingBridge.h"
#include "MissionTemplateResolver.h"
#include "VirtualFlightAssessmentBridge.h"
#include "ManualGeometryBridge.h"
#include "ManualMissionModelAdapter.h"
#include "RouteController.h"
#include "TileCacheManager.h"
#include "TerrainDataService.h"
#include "TerrainDownloadPolicy.h"
#include "CredentialVault.h"
#include "FaaNmsClient.h"
#include "WeatherDataService.h"
#include "PointWeatherService.h"
#include "WeatherCalculationService.h"
#include "WeatherCoverageBridge.h"
#include "gfs_forecast_availability_service.hpp"
#include <QQmlApplicationEngine>
#include <QUrl>
#include <QString>

namespace {
QString gStartupDiagnosticLogPath;
QString gStartupSensitiveValue;
QString gStartupTerrainSensitiveValue;
QMutex gStartupDiagnosticMutex;

void startupDiagnosticMessageHandler(QtMsgType type,
                                     const QMessageLogContext &context,
                                     const QString &message)
{
    QMutexLocker locker(&gStartupDiagnosticMutex);
    QString safeMessage = message;
    if (!gStartupSensitiveValue.isEmpty())
        safeMessage.replace(gStartupSensitiveValue, QStringLiteral("[REDACTED]"));
    if (!gStartupTerrainSensitiveValue.isEmpty())
        safeMessage.replace(gStartupTerrainSensitiveValue, QStringLiteral("[REDACTED]"));

    const char *typeName = "unknown";
    switch (type) {
    case QtDebugMsg: typeName = "debug"; break;
    case QtInfoMsg: typeName = "info"; break;
    case QtWarningMsg: typeName = "warning"; break;
    case QtCriticalMsg: typeName = "critical"; break;
    case QtFatalMsg: typeName = "fatal"; break;
    }

    QFile logFile(gStartupDiagnosticLogPath);
    if (!logFile.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text))
        return;
    const QString category = context.category ? QString::fromUtf8(context.category) : QString();
    const QString source = context.file ? QString::fromUtf8(context.file) : QString();
    const QByteArray line =
        QDateTime::currentDateTime().toString(Qt::ISODateWithMs).toUtf8()
        + " QT_MESSAGE type=" + QByteArray(typeName)
        + " category=" + category.toUtf8()
        + " source=" + source.toUtf8()
        + ":" + QByteArray::number(context.line)
        + " " + safeMessage.toUtf8() + "\n";
    logFile.write(line);
    logFile.flush();
}
} // namespace

int main(int argc, char *argv[])
{
    gStartupDiagnosticLogPath =
        QDir::temp().filePath(QStringLiteral("BlueSkyPRO-startup-diagnostic.log"));
    const auto writeStartupLog = [](const QString &message) {
        QMutexLocker locker(&gStartupDiagnosticMutex);
        QFile logFile(gStartupDiagnosticLogPath);
        if (logFile.open(QIODevice::WriteOnly | QIODevice::Append | QIODevice::Text)) {
            const QByteArray line =
                QDateTime::currentDateTime().toString(Qt::ISODateWithMs).toUtf8()
                + " " + message.toUtf8() + "\n";
            logFile.write(line);
            logFile.flush();
        }
    };

    writeStartupLog(QStringLiteral("START: main entered"));
    // Qt 6 restricts qrc access from WebEngine pages unless the scheme is
    // explicitly registered with the required local/CORS/fetch permissions.
    // Register before QtWebEngine initialization and before QGuiApplication.
    QWebEngineUrlScheme qrcScheme(QByteArrayLiteral("qrc"));
    qrcScheme.setFlags(QWebEngineUrlScheme::SecureScheme
                       | QWebEngineUrlScheme::LocalAccessAllowed
                       | QWebEngineUrlScheme::CorsEnabled
                       | QWebEngineUrlScheme::ViewSourceAllowed
                       | QWebEngineUrlScheme::FetchApiAllowed);
    QWebEngineUrlScheme::registerScheme(qrcScheme);
    writeStartupLog(QStringLiteral("CHECKPOINT: qrc URL scheme registered"));
    writeStartupLog(QStringLiteral("CHECKPOINT: before QtWebEngineQuick::initialize"));
    QtWebEngineQuick::initialize();
    writeStartupLog(QStringLiteral("CHECKPOINT: after QtWebEngineQuick::initialize"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before QGuiApplication constructor"));
    QGuiApplication app(argc, argv);
    QFont uiFont(QStringLiteral("Roboto"));
    uiFont.setWeight(QFont::Normal);
    app.setFont(uiFont);
    qInstallMessageHandler(startupDiagnosticMessageHandler);
    writeStartupLog(QStringLiteral("CHECKPOINT: Qt message handler installed"));
    writeStartupLog(QStringLiteral("CHECKPOINT: after QGuiApplication constructor"));

    // Define stable identity before QML components create QSettings instances.
    QCoreApplication::setOrganizationName(QStringLiteral("BlueSky PRO"));
    QCoreApplication::setOrganizationDomain(QStringLiteral("blueskypro.local"));
    QCoreApplication::setApplicationName(QStringLiteral("BlueSky PRO"));
    writeStartupLog(QStringLiteral("CHECKPOINT: application identity configured"));

    QQmlApplicationEngine engine;
    writeStartupLog(QStringLiteral("CHECKPOINT: QQmlApplicationEngine constructed"));

    QObject::connect(
        &engine,
        &QQmlApplicationEngine::warnings,
        &engine,
        [&writeStartupLog](const QList<QQmlError> &warnings) {
            for (const QQmlError &warning : warnings) {
                writeStartupLog(QStringLiteral("QML WARNING: ") + warning.toString());
            }
        });

    writeStartupLog(QStringLiteral("CHECKPOINT: before PlanningBridge constructor"));
    PlanningBridge planningBridge;
    Mt01MappingBridge mt01MappingBridge;
    MissionTemplateResolver missionTemplateResolver;
    writeStartupLog(QStringLiteral("CHECKPOINT: after PlanningBridge constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before VirtualFlightAssessmentBridge constructor"));
    VirtualFlightAssessmentBridge virtualFlightAssessmentBridge;
    writeStartupLog(QStringLiteral("CHECKPOINT: after VirtualFlightAssessmentBridge constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before ManualGeometryBridge constructor"));
    ManualGeometryBridge manualGeometryBridge;
    writeStartupLog(QStringLiteral("CHECKPOINT: after ManualGeometryBridge constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before ManualMissionModelAdapter constructor"));
    ManualMissionModelAdapter manualMissionModelAdapter;
    writeStartupLog(QStringLiteral("CHECKPOINT: after ManualMissionModelAdapter constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before RouteController constructor"));
    RouteController routeController;
    writeStartupLog(QStringLiteral("CHECKPOINT: after RouteController constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before TileCacheManager constructor"));
    TileCacheManager tileCacheManager;
    TerrainDataService terrainDataService;
    writeStartupLog(QStringLiteral("CHECKPOINT: after TileCacheManager constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before CredentialVault constructor"));
    CredentialVault credentialVault;
    writeStartupLog(QStringLiteral("CHECKPOINT: after CredentialVault constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before FaaNmsClient constructor"));
    FaaNmsClient faaNmsClient(&credentialVault);
    writeStartupLog(QStringLiteral("CHECKPOINT: after FaaNmsClient constructor"));

    writeStartupLog(QStringLiteral("CHECKPOINT: before WeatherDataService constructor"));
    WeatherDataService weatherDataService;
    // Keep administrator probes isolated from the pilot and active mission.
    PointWeatherService pilotPointWeather;
    PointWeatherService adminPointWeather;
    bluesky::weather::GfsForecastAvailabilityService adminWindAvailability;
    writeStartupLog(QStringLiteral("CHECKPOINT: after WeatherDataService constructor"));
    WeatherCalculationService weatherCalculationService;
    WeatherCoverageBridge weatherCoverageBridge;
    bluesky::weather::GfsForecastAvailabilityService gfsForecastAvailabilityService;

    // The QML WebChannel wrapper owns the WebEngine transport; bridge QObjects
    // remain owned by this scope and are exposed as context properties below.

    engine.rootContext()->setContextProperty(QStringLiteral("planningBridge"), &planningBridge);
    engine.rootContext()->setContextProperty(QStringLiteral("mt01MappingBridge"), &mt01MappingBridge);
    engine.rootContext()->setContextProperty(QStringLiteral("missionTemplateResolver"), &missionTemplateResolver);
    engine.rootContext()->setContextProperty(QStringLiteral("virtualFlightAssessmentBridge"), &virtualFlightAssessmentBridge);
    engine.rootContext()->setContextProperty(QStringLiteral("manualGeometryBridge"), &manualGeometryBridge);
    engine.rootContext()->setContextProperty(QStringLiteral("manualMissionModelAdapter"), &manualMissionModelAdapter);
    engine.rootContext()->setContextProperty(QStringLiteral("routeController"), &routeController);
    // Explicit alias avoids QML property-name shadowing in component bindings.
    engine.rootContext()->setContextProperty(QStringLiteral("canonicalRouteController"), &routeController);
    engine.rootContext()->setContextProperty(QStringLiteral("tileCacheManager"), &tileCacheManager);
    engine.rootContext()->setContextProperty(QStringLiteral("terrainDataService"), &terrainDataService);
    engine.rootContext()->setContextProperty(QStringLiteral("terrainDataServiceContext"), &terrainDataService);
    engine.rootContext()->setContextProperty(QStringLiteral("credentialVault"), &credentialVault);
    engine.rootContext()->setContextProperty(QStringLiteral("faaNmsClient"), &faaNmsClient);
    engine.rootContext()->setContextProperty(QStringLiteral("pilotPointWeather"), &pilotPointWeather);
    engine.rootContext()->setContextProperty(QStringLiteral("adminPointWeather"), &adminPointWeather);
    engine.rootContext()->setContextProperty(QStringLiteral("adminWindAvailability"), &adminWindAvailability);
    engine.rootContext()->setContextProperty(QStringLiteral("weatherDataService"), &weatherDataService);
    engine.rootContext()->setContextProperty(QStringLiteral("weatherCalculationService"), &weatherCalculationService);
    // Explicit aliases prevent MissionProfileWindow properties from shadowing context objects.
    engine.rootContext()->setContextProperty(QStringLiteral("weatherDataServiceContext"), &weatherDataService);
    engine.rootContext()->setContextProperty(QStringLiteral("weatherCalculationServiceContext"), &weatherCalculationService);
    engine.rootContext()->setContextProperty(QStringLiteral("weatherCoverageBridge"), &weatherCoverageBridge);
    engine.rootContext()->setContextProperty(QStringLiteral("gfsForecastAvailabilityService"), &gfsForecastAvailabilityService);
    writeStartupLog(QStringLiteral("CHECKPOINT: C++ context properties configured"));

    const QString yandexMapsApiKey = qEnvironmentVariable("BLUESKY_YANDEX_MAPS_API_KEY");
    engine.rootContext()->setContextProperty(QStringLiteral("yandexMapsApiKey"), yandexMapsApiKey);
    QString mapTilerApiKey = qEnvironmentVariable("BLUESKY_MAPTILER_API_KEY").trimmed();
    if (mapTilerApiKey.isEmpty()) mapTilerApiKey = credentialVault.readSecret(QStringLiteral("maptiler")).trimmed();

    // Native DEM requests can require a different permitted client than the browser map.
    // Shared-key compatibility applies only when no dedicated key is configured; never
    // switch credentials automatically in response to a provider rejection.
    const QString demEnvironmentKey = qEnvironmentVariable("BLUESKY_MAPTILER_DEM_API_KEY").trimmed();
    const QString demVaultKey = demEnvironmentKey.isEmpty()
        ? credentialVault.readSecret(QStringLiteral("maptiler_dem")).trimmed() : QString();
    const auto demSource = selectTerrainCredentialSource(
        !demEnvironmentKey.isEmpty(), !demVaultKey.isEmpty(), !mapTilerApiKey.isEmpty());
    QString terrainApiKey;
    switch (demSource) {
    case TerrainCredentialSource::DedicatedEnvironment: terrainApiKey = demEnvironmentKey; break;
    case TerrainCredentialSource::DedicatedVault: terrainApiKey = demVaultKey; break;
    case TerrainCredentialSource::SharedMapKey: terrainApiKey = mapTilerApiKey; break;
    case TerrainCredentialSource::Missing: break;
    }
    {
        QMutexLocker locker(&gStartupDiagnosticMutex);
        gStartupSensitiveValue = mapTilerApiKey;
        gStartupTerrainSensitiveValue = terrainApiKey;
    }
    engine.rootContext()->setContextProperty(QStringLiteral("mapTilerApiKey"), mapTilerApiKey);
    engine.rootContext()->setContextProperty(QStringLiteral("terrainNativeApiKey"), terrainApiKey);
    engine.rootContext()->setContextProperty(QStringLiteral("terrainNativeCredentialSource"),
        QString::fromLatin1(terrainCredentialSourceLabel(demSource)));
    const QString cartoApiKey = qEnvironmentVariable("BLUESKY_CARTO_API_KEY");
    engine.rootContext()->setContextProperty(QStringLiteral("cartoApiKey"), cartoApiKey);
    writeStartupLog(QStringLiteral("CHECKPOINT: map provider configuration loaded"));

    const QUrl url(QStringLiteral("qrc:/qt/qml/BlueSky/PRO/qml/App.qml"));
    QObject::connect(
        &engine,
        &QQmlApplicationEngine::objectCreationFailed,
        &app,
        [&writeStartupLog]() {
            writeStartupLog(QStringLiteral("ERROR: QQmlApplicationEngine objectCreationFailed"));
            QCoreApplication::exit(-1);
        },
        Qt::QueuedConnection);

    writeStartupLog(QStringLiteral("CHECKPOINT: before engine.load(App.qml)"));
    engine.load(url);
    writeStartupLog(QStringLiteral("CHECKPOINT: after engine.load(App.qml)"));

    QObject::connect(&app, &QCoreApplication::aboutToQuit, &app, [&writeStartupLog]() {
        writeStartupLog(QStringLiteral("CHECKPOINT: application aboutToQuit"));
    });

    writeStartupLog(QStringLiteral("CHECKPOINT: entering app.exec"));
    return app.exec();
}
