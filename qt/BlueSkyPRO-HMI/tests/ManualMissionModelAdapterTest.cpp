#include "ManualMissionModelAdapter.h"

#include <QCoreApplication>
#include <QFile>
#include <QJSEngine>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QVariantMap>
#include <QString>

#include <cassert>

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    ManualMissionModelAdapter adapter;

    const QString geometry = QStringLiteral(
        "{\"origin\":{\"longitudeDeg\":30.2,\"latitudeDeg\":59.3,\"coordinateReferenceSystem\":\"EPSG:4326\",\"originKind\":\"PLANNED_TAKEOFF\"},\"objects\":[{"
        "\"geometryId\":\"GEO-MT-01-1\","
        "\"geometryType\":\"POLYGON_AOI\","
        "\"coordinateReferenceSystem\":\"EPSG:4326\","
        "\"coordinates\":[[30.0,59.0],[30.01,59.0],[30.01,59.01],[30.0,59.0]],"
        "\"templateIds\":[\"MT-01\"],\"version\":1}]}");

    const QVariantMap valid = adapter.buildMission(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-1"), 3, true);
    assert(valid.value(QStringLiteral("valid")).toBool());
    assert(valid.value(QStringLiteral("structuralValidationOnly")).toBool());
    assert(!valid.value(QStringLiteral("flightReleaseEligible")).toBool());

    const QJsonDocument canonical = QJsonDocument::fromJson(
        valid.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    assert(canonical.isObject());
    assert(canonical.object().value(QStringLiteral("missionMode")).toString() == QStringLiteral("MANUAL"));
    assert(canonical.object().value(QStringLiteral("geometryObjects")).toArray().size() == 1);

    // A planned takeoff origin is explicit and remains separate from work geometry.
    const QString withOrigin = QString::fromUtf8(
        R"json({"origin":{"longitudeDeg":30.2,"latitudeDeg":59.3,"coordinateReferenceSystem":"EPSG:4326","originKind":"PLANNED_TAKEOFF","horizontalAccuracyM":1.5,"trueNorthBearingDeg":12.0},"objects":[{"geometryId":"GEO-ORIGIN-TEST","geometryType":"POLYGON_AOI","coordinateReferenceSystem":"EPSG:4326","coordinates":[[30.0,59.0],[30.01,59.0],[30.01,59.01],[30.0,59.0]],"templateIds":["MT-01"],"version":1}]})json");
    const QVariantMap anchored = adapter.buildMission(
        withOrigin, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-ORIGIN"), 1, true);
    assert(anchored.value(QStringLiteral("valid")).toBool());
    const QJsonDocument anchoredCanonical = QJsonDocument::fromJson(
        anchored.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    const QJsonObject origin = anchoredCanonical.object().value(QStringLiteral("origin")).toObject();
    assert(origin.value(QStringLiteral("originKind")).toString() == QStringLiteral("PLANNED_TAKEOFF"));
    assert(origin.value(QStringLiteral("longitudeDeg")).toDouble() == 30.2);
    assert(origin.value(QStringLiteral("horizontalAccuracyM")).toDouble() == 1.5);
    assert(origin.value(QStringLiteral("trueNorthBearingDeg")).toDouble() == 12.0);

    const QString invalidOrigin = QString::fromUtf8(
        R"json({"origin":{"longitudeDeg":181.0,"latitudeDeg":59.3,"coordinateReferenceSystem":"EPSG:4326","originKind":"PLANNED_TAKEOFF"},"objects":[]})json");
    const QVariantMap rejectedOrigin = adapter.buildMission(
        invalidOrigin, {}, QStringLiteral("MISSION-ORIGIN-BAD"), 1, true);
    assert(!rejectedOrigin.value(QStringLiteral("valid")).toBool());
    assert(rejectedOrigin.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MISSION_ORIGIN_COORDINATE_INVALID")));

    const QString unsupportedOriginCrs = QString::fromUtf8(
        R"json({"origin":{"longitudeDeg":30.2,"latitudeDeg":59.3,"coordinateReferenceSystem":"EPSG:3857","originKind":"PLANNED_TAKEOFF"},"objects":[{"geometryId":"GEO-ORIGIN-CRS","geometryType":"POLYGON_AOI","coordinateReferenceSystem":"EPSG:4326","coordinates":[[30.0,59.0],[30.01,59.0],[30.01,59.01],[30.0,59.0]],"templateIds":["MT-01"],"version":1}]})json");
    const QVariantMap rejectedOriginCrs = adapter.buildMission(
        unsupportedOriginCrs, {QStringLiteral("MT-01")},
        QStringLiteral("MISSION-ORIGIN-CRS"), 1, true);
    assert(!rejectedOriginCrs.value(QStringLiteral("valid")).toBool());
    assert(rejectedOriginCrs.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MISSION_ORIGIN_CRS_UNSUPPORTED")));

    // Explicit altitude and its datum must survive map JSON -> typed model -> canonical JSON.
    const QString routeWithDatum = QString::fromUtf8(R"json({"origin":{"longitudeDeg":30.2,"latitudeDeg":59.3,"coordinateReferenceSystem":"EPSG:4326","originKind":"PLANNED_TAKEOFF"},"objects":[{"geometryId":"GEO-MT-05-1","geometryType":"CORRIDOR","coordinateReferenceSystem":"EPSG:4326","coordinates":[[30.0,59.0,40.0,"AGL"],[30.01,59.01,45.0,"AGL"]],"templateIds":["MT-05"],"version":1}]})json");
    const QVariantMap route = adapter.buildMission(
        routeWithDatum, {QStringLiteral("MT-05")}, QStringLiteral("MISSION-ROUTE"), 1, true);
    assert(route.value(QStringLiteral("valid")).toBool());
    const QJsonDocument routeCanonical = QJsonDocument::fromJson(
        route.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    const QJsonArray routeObjects = routeCanonical.object()
        .value(QStringLiteral("geometryObjects")).toArray();
    const QJsonArray routeCoordinates = routeObjects.at(0).toObject()
        .value(QStringLiteral("coordinates")).toArray();
    assert(routeCoordinates.at(0).toArray().at(2).toDouble() == 40.0);
    assert(routeCoordinates.at(0).toArray().at(3).toString() == QStringLiteral("AGL"));

    // Missing datum is preserved as missing, never silently inferred by the adapter.
    const QString routeWithoutDatum = QString::fromUtf8(R"json({"origin":{"longitudeDeg":30.2,"latitudeDeg":59.3,"coordinateReferenceSystem":"EPSG:4326","originKind":"PLANNED_TAKEOFF"},"objects":[{"geometryId":"GEO-MT-05-2","geometryType":"CORRIDOR","coordinateReferenceSystem":"EPSG:4326","coordinates":[[30.0,59.0,40.0],[30.01,59.01,45.0]],"templateIds":["MT-05"],"version":1}]})json");
    const QVariantMap routeNoDatum = adapter.buildMission(
        routeWithoutDatum, {QStringLiteral("MT-05")}, QStringLiteral("MISSION-ROUTE"), 2, true);
    assert(routeNoDatum.value(QStringLiteral("valid")).toBool());
    const QJsonDocument noDatumCanonical = QJsonDocument::fromJson(
        routeNoDatum.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    const QJsonArray noDatumCoordinates = noDatumCanonical.object()
        .value(QStringLiteral("geometryObjects")).toArray().at(0).toObject()
        .value(QStringLiteral("coordinates")).toArray();
    assert(noDatumCoordinates.at(0).toArray().size() == 3);

    const QVariantMap incomplete = adapter.buildMission(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-1"), 4, false);
    assert(!incomplete.value(QStringLiteral("valid")).toBool());
    assert(incomplete.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MANUAL_GEOMETRY_COMPOSITION_INCOMPLETE")));

    const QString invalidCoordinate = QStringLiteral(
        "{\"origin\":{\"longitudeDeg\":30.2,\"latitudeDeg\":59.3,\"coordinateReferenceSystem\":\"EPSG:4326\",\"originKind\":\"PLANNED_TAKEOFF\"},\"objects\":[{"
        "\"geometryId\":\"GEO-BAD\",\"geometryType\":\"WAYPOINT_ROUTE\","
        "\"coordinateReferenceSystem\":\"EPSG:4326\","
        "\"coordinates\":[[181.0,59.0],[30.0,59.01]],"
        "\"templateIds\":[\"MT-03\"],\"version\":1}]}");
    const QVariantMap invalid = adapter.buildMission(
        invalidCoordinate, {QStringLiteral("MT-03")}, QStringLiteral("MISSION-1"), 5, true);
    assert(!invalid.value(QStringLiteral("valid")).toBool());
    assert(invalid.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("GEOMETRY_COORDINATE_INVALID:GEO-BAD")));

    const QVariantMap malformed = adapter.buildMission(
        QStringLiteral("{\"objects\":{}}"), {QStringLiteral("MT-01")},
        QStringLiteral("MISSION-1"), 6, true);
    assert(!malformed.value(QStringLiteral("valid")).toBool());
    assert(malformed.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MANUAL_GEOMETRY_JSON_INVALID")));


    // v2 serializes the full mission context and preserves an unassigned draft
    // as DRAFT; route calculation itself must reject missing vehicle/equipment.
    QVariantMap mt01Context{
        {QStringLiteral("taskDescription"), QStringLiteral("Картографировать AOI")},
        {QStringLiteral("objective"), QStringLiteral("Получить ортофотоплан")},
        {QStringLiteral("taskType"), QStringLiteral("MAPPING")},
        {QStringLiteral("executionMode"), QStringLiteral("PHYSICAL")},
        {QStringLiteral("vehicleAssignments"), QVariantList{}},
        {QStringLiteral("equipmentAssignments"), QVariantList{}}
    };
    const QVariantMap v2 = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-V2"), 7, true, mt01Context);
    assert(v2.value(QStringLiteral("valid")).toBool());
    assert(v2.value(QStringLiteral("schemaVersion")).toString() == QStringLiteral("2"));
    assert(!v2.value(QStringLiteral("configurationComplete")).toBool());
    const QJsonDocument v2Document = QJsonDocument::fromJson(
        v2.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    assert(v2Document.isObject());
    const QJsonObject v2Object = v2Document.object();
    assert(v2Object.value(QStringLiteral("status")).toString() == QStringLiteral("DRAFT"));
    const QJsonObject lifecycle = v2Object.value(QStringLiteral("lifecycle")).toObject();
    assert(lifecycle.value(QStringLiteral("state")).toString() == QStringLiteral("DRAFT"));
    assert(lifecycle.value(QStringLiteral("missionId")).toString() == QStringLiteral("MISSION-V2"));
    assert(lifecycle.value(QStringLiteral("missionVersion")).toInt() == 7);
    assert(lifecycle.value(QStringLiteral("nextEventSequence")).toInt() == 1);
    assert(lifecycle.value(QStringLiteral("history")).toArray().isEmpty());
    assert(v2Object.value(QStringLiteral("task")).toObject()
               .value(QStringLiteral("description")).toString() == QStringLiteral("Картографировать AOI"));
    assert(v2Object.value(QStringLiteral("vehicleAssignments")).toArray().isEmpty());
    assert(v2Object.value(QStringLiteral("equipmentAssignments")).toArray().isEmpty());
    const QJsonObject physicalExecution = v2Object.value(QStringLiteral("executionContext")).toObject();
    assert(physicalExecution.value(QStringLiteral("mode")).toString() == QStringLiteral("PHYSICAL"));
    assert(physicalExecution.value(QStringLiteral("vehicleSourceProvenanceRequired")).toString()
           == QStringLiteral("PHYSICAL_LIVE"));
    assert(physicalExecution.value(QStringLiteral("releaseTarget")).toString()
           == QStringLiteral("PHYSICAL_UAV"));
    assert(physicalExecution.value(QStringLiteral("esorvdSubmissionAllowed")).toBool());
    assert(v2.value(QStringLiteral("operationsAutoGenerated")).toBool());
    assert(!v2.value(QStringLiteral("taskExecutionEstimatesReady")).toBool());
    const QJsonArray generatedOperations =
        v2Object.value(QStringLiteral("operations")).toArray();
    assert(generatedOperations.size() == 1);
    const QJsonObject generatedMapping = generatedOperations.at(0).toObject();
    assert(generatedMapping.value(QStringLiteral("templateId")).toString()
           == QStringLiteral("MT-01"));
    assert(generatedMapping.value(QStringLiteral("operationType")).toString()
           == QStringLiteral("MAPPING_SWATH"));
    assert(generatedMapping.value(QStringLiteral("geometryId")).toString()
           == QStringLiteral("GEO-MT-01-1"));
    assert(generatedMapping.value(QStringLiteral("executionEstimate")).toObject()
               .value(QStringLiteral("state")).toString() == QStringLiteral("UNRESOLVED"));

    mt01Context.remove(QStringLiteral("objective"));
    const QVariantMap missingIntent = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-V2"), 8, true, mt01Context);
    assert(!missingIntent.value(QStringLiteral("valid")).toBool());
    assert(missingIntent.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MISSION_OBJECTIVE_REQUIRED")));


    QVariantMap autoContext{
        {QStringLiteral("taskDescription"), QStringLiteral("Картографирование участка")},
        {QStringLiteral("objective"), QStringLiteral("Создать ортофотоплан")},
        {QStringLiteral("taskType"), QStringLiteral("MAPPING")},
        {QStringLiteral("executionMode"), QStringLiteral("PHYSICAL")},
        {QStringLiteral("vehicleAssignments"), QVariantList{}},
        {QStringLiteral("equipmentAssignments"), QVariantList{}}
    };
    const QVariantMap autoMission = adapter.buildAutoMissionV2(
        {QStringLiteral("MT-01")}, QStringLiteral("MISSION-AUTO-V2"), 1, autoContext);
    assert(autoMission.value(QStringLiteral("valid")).toBool());
    const QJsonDocument autoDocument = QJsonDocument::fromJson(
        autoMission.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    assert(autoDocument.isObject());
    assert(autoDocument.object().value(QStringLiteral("missionMode")).toString() == QStringLiteral("AUTO"));
    assert(autoDocument.object().value(QStringLiteral("status")).toString() == QStringLiteral("DRAFT"));
    const QJsonObject autoExecution = autoDocument.object()
        .value(QStringLiteral("executionContext")).toObject();
    assert(autoExecution.value(QStringLiteral("mode")).toString() == QStringLiteral("PHYSICAL"));
    assert(autoExecution.value(QStringLiteral("esorvdSubmissionAllowed")).toBool());
    const QJsonObject autoLifecycle = autoDocument.object()
        .value(QStringLiteral("lifecycle")).toObject();
    assert(autoLifecycle.value(QStringLiteral("state")).toString() == QStringLiteral("DRAFT"));
    assert(autoLifecycle.value(QStringLiteral("missionId")).toString()
           == QStringLiteral("MISSION-AUTO-V2"));
    assert(autoDocument.object().value(QStringLiteral("geometryObjects")).toArray().isEmpty());
    assert(!autoMission.value(QStringLiteral("flightReleaseEligible")).toBool());

    // Virtual mission metadata is explicit and cannot request an external
    // flight-plan submission or physical-aircraft release.
    QVariantMap virtualContext = mt01Context;
    // The preceding negative test removes objective from mt01Context; restore
    // a valid task intent so this case isolates execution-mode serialization.
    virtualContext.insert(QStringLiteral("objective"), QStringLiteral("Виртуальная проверка картографирования"));
    virtualContext.insert(QStringLiteral("executionMode"), QStringLiteral("VIRTUAL"));
    const QVariantMap virtualMission = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-VIRTUAL"), 1,
        true, virtualContext);
    assert(virtualMission.value(QStringLiteral("valid")).toBool());
    const QJsonDocument virtualDocument = QJsonDocument::fromJson(
        virtualMission.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    const QJsonObject virtualExecution = virtualDocument.object()
        .value(QStringLiteral("executionContext")).toObject();
    assert(virtualExecution.value(QStringLiteral("mode")).toString() == QStringLiteral("VIRTUAL"));
    assert(virtualExecution.value(QStringLiteral("vehicleSourceProvenanceRequired")).toString()
           == QStringLiteral("SIL_FIXTURE"));
    assert(virtualExecution.value(QStringLiteral("releaseTarget")).toString()
           == QStringLiteral("SIMULATOR_ONLY"));
    assert(virtualExecution.value(QStringLiteral("authorizationPath")).toString()
           == QStringLiteral("NOT_APPLICABLE"));
    assert(!virtualExecution.value(QStringLiteral("esorvdSubmissionAllowed")).toBool());

    // Exercise the same catalogue file the HMI uses, including its non-operational states.
    QFile catalogue(QStringLiteral(":/qml/UavReferenceCatalog.js"));
    assert(catalogue.open(QIODevice::ReadOnly));
    assert(catalogue.readLine().trimmed() == ".pragma library");
    QJSEngine js;
    const auto loaded = js.evaluate(QString::fromUtf8(catalogue.readAll()));
    assert(!loaded.isError());
    assert(js.evaluate("virtualMt01Reference('PHYSICAL',['MT-01'])").isNull());
    assert(js.evaluate("virtualMt01Reference('VIRTUAL',['MT-02'])").isNull());
    assert(js.evaluate("virtualMt01Reference('VIRTUAL',['MT-01','MT-02'])").isNull());
    const auto ref = js.evaluate("virtualMt01Reference('VIRTUAL',['MT-01'])").toVariant().toMap();
    const auto aircraft = ref.value("vehicle").toMap();
    const auto camera = ref.value("camera").toMap();
    const auto optics = ref.value("cameraParameters").toMap();
    assert(aircraft.value("referenceModelId").toString() == "DJI-MAVIC-3E");
    assert(aircraft.value("recordOrigin").toString() == "SIL_FIXTURE");
    assert(aircraft.value("validationState").toString() == "REFERENCE_ONLY");
    assert(!aircraft.value("vehicleId").toString().isEmpty());
    assert(camera.value("vehicleId") == aircraft.value("vehicleId"));
    assert(camera.value("equipmentId") == optics.value("cameraConfigurationId"));
    assert(camera.value("verificationState").toString() == "NOT_VERIFIED");
    assert(optics.value("imageWidthPx").toInt() == 5280 && optics.value("imageHeightPx").toInt() == 3956);
    assert(!optics.value("intrinsicCalibrationVerified").toBool());
    auto referenceDraft = virtualContext;
    referenceDraft.insert("vehicleAssignments", QVariantList{aircraft});
    referenceDraft.insert("equipmentAssignments", QVariantList{camera});
    const auto mapping = adapter.buildMissionV2(geometry, {"MT-01"}, "MAP-VF", 1, true, referenceDraft);
    const auto automatic = adapter.buildAutoMissionV2({"MT-01"}, "AUTO-VF", 1, referenceDraft);
    for (const auto &draft : {mapping, automatic}) {
        assert(draft.value("valid").toBool());
        assert(!draft.value("configurationComplete").toBool());
        assert(!draft.value("flightReleaseEligible").toBool());
        const auto model = QJsonDocument::fromJson(draft.value("missionModelJson").toByteArray()).object();
        assert(model.value("vehicleAssignments").toArray().first().toObject().value("vehicleId").toString()
               == aircraft.value("vehicleId").toString());
        assert(!model.value("executionContext").toObject().value("esorvdSubmissionAllowed").toBool());
    }
    const auto mapModel = QJsonDocument::fromJson(mapping.value("missionModelJson").toByteArray()).object();
    const auto operation = mapModel.value("operations").toArray().first().toObject();
    assert(operation.value("equipmentIds").toArray().first().toString() == "DJI-MAVIC-3E-WIDE");
    referenceDraft.insert("executionMode", "PHYSICAL");
    assert(!adapter.buildMissionV2(geometry, {"MT-01"}, "MAP-PH", 2, true, referenceDraft).value("valid").toBool());
    referenceDraft.insert("vehicleAssignments", QVariantList{});
    assert(!adapter.buildAutoMissionV2({"MT-01"}, "AUTO-PH", 2, referenceDraft).value("valid").toBool());

    QVariantMap missingExecutionContext = mt01Context;
    missingExecutionContext.remove(QStringLiteral("executionMode"));
    const QVariantMap missingExecutionMission = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-MISSING-MODE"),
        1, true, missingExecutionContext);
    assert(!missingExecutionMission.value(QStringLiteral("valid")).toBool());
    assert(missingExecutionMission.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MISSION_EXECUTION_MODE_REQUIRED")));

    QVariantMap invalidExecutionContext = mt01Context;
    invalidExecutionContext.insert(QStringLiteral("executionMode"), QStringLiteral("SIMULATED"));
    const QVariantMap invalidExecutionMission = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-INVALID-MODE"),
        1, true, invalidExecutionContext);
    assert(!invalidExecutionMission.value(QStringLiteral("valid")).toBool());
    assert(invalidExecutionMission.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MISSION_EXECUTION_MODE_INVALID")));

    QVariantMap virtualAutoContext = autoContext;
    virtualAutoContext.insert(QStringLiteral("executionMode"), QStringLiteral("VIRTUAL"));
    const QVariantMap virtualAutoMission = adapter.buildAutoMissionV2(
        {QStringLiteral("MT-01")}, QStringLiteral("MISSION-AUTO-VIRTUAL"), 1,
        virtualAutoContext);
    assert(virtualAutoMission.value(QStringLiteral("valid")).toBool());
    const QJsonDocument virtualAutoDocument = QJsonDocument::fromJson(
        virtualAutoMission.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    assert(virtualAutoDocument.object().value(QStringLiteral("executionContext"))
               .toObject().value(QStringLiteral("mode")).toString()
           == QStringLiteral("VIRTUAL"));
    assert(!virtualAutoDocument.object().value(QStringLiteral("executionContext"))
                .toObject().value(QStringLiteral("esorvdSubmissionAllowed")).toBool());

    // A validated operation must resolve to selected geometry, assigned
    // equipment and the exact approved vehicle configuration.
    QVariantMap operationVehicle{
        {QStringLiteral("vehicleId"), QStringLiteral("UAV-01")},
        {QStringLiteral("configurationId"), QStringLiteral("CFG-ID-01")},
        {QStringLiteral("configurationVersion"), QStringLiteral("CFG-01")},
        {QStringLiteral("configurationType"), QStringLiteral("STANDARD")},
        {QStringLiteral("validationState"), QStringLiteral("APPROVED")},
        {QStringLiteral("approvalState"), QStringLiteral("APPROVED")}
    };
    QVariantMap operationEquipment{
        {QStringLiteral("vehicleId"), QStringLiteral("UAV-01")},
        {QStringLiteral("equipmentId"), QStringLiteral("EQUIP-01")},
        {QStringLiteral("equipmentProfileId"), QStringLiteral("EQUIP-PROFILE-01")},
        {QStringLiteral("equipmentClass"), QStringLiteral("CAMERA")},
        {QStringLiteral("configurationVersion"), QStringLiteral("EQUIP-CFG-01")},
        {QStringLiteral("compatibilityState"), QStringLiteral("COMPATIBLE")},
        {QStringLiteral("verificationState"), QStringLiteral("VERIFIED")},
        {QStringLiteral("calibrationState"), QStringLiteral("VERIFIED")}
    };
    QVariantMap validatedEstimate{
        {QStringLiteral("state"), QStringLiteral("VALIDATED")},
        {QStringLiteral("durationS"), 420.0},
        {QStringLiteral("energyWh"), 18.5},
        {QStringLiteral("sourceType"), QStringLiteral("EQUIPMENT_MODEL")},
        {QStringLiteral("sourceId"), QStringLiteral("CAMERA-PERFORMANCE-01")},
        {QStringLiteral("sourceVersion"), QStringLiteral("2")},
        {QStringLiteral("methodVersion"), QStringLiteral("method-3")},
        {QStringLiteral("vehicleId"), QStringLiteral("UAV-01")},
        {QStringLiteral("vehicleConfigurationVersion"), QStringLiteral("CFG-01")},
        {QStringLiteral("equipmentProfileIds"), QVariantList{QStringLiteral("EQUIP-PROFILE-01")}}
    };
    QVariantMap mappedOperation{
        {QStringLiteral("operationId"), QStringLiteral("OP-01")},
        {QStringLiteral("templateId"), QStringLiteral("MT-01")},
        {QStringLiteral("operationType"), QStringLiteral("MAPPING_SWATH")},
        {QStringLiteral("geometryId"), QStringLiteral("GEO-MT-01-1")},
        {QStringLiteral("equipmentIds"), QVariantList{QStringLiteral("EQUIP-01")}},
        {QStringLiteral("executionEstimate"), validatedEstimate}
    };
    QVariantMap operationContext{
        {QStringLiteral("taskDescription"), QStringLiteral("Картографировать AOI")},
        {QStringLiteral("objective"), QStringLiteral("Получить ортофотоплан")},
        {QStringLiteral("taskType"), QStringLiteral("MAPPING")},
        {QStringLiteral("executionMode"), QStringLiteral("PHYSICAL")},
        {QStringLiteral("vehicleAssignments"), QVariantList{operationVehicle}},
        {QStringLiteral("equipmentAssignments"), QVariantList{operationEquipment}},
        {QStringLiteral("operations"), QVariantList{mappedOperation}}
    };
    const QVariantMap operationMission = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-OPS"), 1, true, operationContext);
    assert(operationMission.value(QStringLiteral("valid")).toBool());
    assert(operationMission.value(QStringLiteral("taskExecutionEstimatesReady")).toBool());
    const QJsonDocument operationDocument = QJsonDocument::fromJson(
        operationMission.value(QStringLiteral("missionModelJson")).toString().toUtf8());
    const QJsonArray serializedOperationArray = operationDocument.object()
        .value(QStringLiteral("operations")).toArray();
    assert(serializedOperationArray.size() == 1);
    assert(serializedOperationArray.at(0).toObject().value(QStringLiteral("operationId")).toString()
           == QStringLiteral("OP-01"));

    QVariantMap unresolvedOperation = mappedOperation;
    unresolvedOperation.insert(QStringLiteral("executionEstimate"),
                                QVariantMap{{QStringLiteral("state"), QStringLiteral("UNRESOLVED")}});
    operationContext.insert(QStringLiteral("operations"), QVariantList{unresolvedOperation});
    const QVariantMap unresolvedMission = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-OPS-UNRESOLVED"),
        1, true, operationContext);
    assert(unresolvedMission.value(QStringLiteral("valid")).toBool());
    assert(!unresolvedMission.value(QStringLiteral("taskExecutionEstimatesReady")).toBool());

    QVariantMap mismatchedOperation = mappedOperation;
    QVariantMap mismatchedEstimate = validatedEstimate;
    mismatchedEstimate.insert(QStringLiteral("vehicleConfigurationVersion"), QStringLiteral("CFG-OLD"));
    mismatchedOperation.insert(QStringLiteral("executionEstimate"), mismatchedEstimate);
    operationContext.insert(QStringLiteral("operations"), QVariantList{mismatchedOperation});
    const QVariantMap rejectedOperation = adapter.buildMissionV2(
        geometry, {QStringLiteral("MT-01")}, QStringLiteral("MISSION-OPS-MISMATCH"),
        1, true, operationContext);
    assert(!rejectedOperation.value(QStringLiteral("valid")).toBool());
    assert(rejectedOperation.value(QStringLiteral("errors")).toStringList().contains(
        QStringLiteral("MISSION_OPERATION_VEHICLE_CONFIGURATION_MISMATCH:OP-01")));

    return 0;
}
