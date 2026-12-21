import QtQuick
import QtTest
import "../../qml" as Hmi

Item {
    width: 1600
    height: 960
    QtObject {
        id: planningBridge
        signal resultChanged()
        function synchronizeDraftMissionLifecycle(model) { return !!model }
        function clear() {}
    }
    QtObject {
        id: manualGeometryBridge
        signal geometryChanged()
        signal compositionCompleteChanged()
        property string geometryJson: JSON.stringify({geometryObjects: [
            {geometryType: "POLYGON", coordinates: [[37,55],[37,55.01],[37.01,55]]}
        ]})
    }
    QtObject {
        id: manualMissionModelAdapter
        property var lastContext
        function buildMissionV2(geometry, ids, missionId, version, complete, context) {
            lastContext = context
            return {valid: true, missionModelJson: geometry}
        }
        function buildAutoMissionV2(ids, missionId, version, context) {
            return {valid: true, missionModelJson: JSON.stringify({missionId, version, context})}
        }
    }
    QtObject {
        id: mt01MappingBridge
        property int calculations: 0
        property string snapshot: ""
        property var lastParameters
        function calculate(model, parameters) {
            ++calculations
            snapshot = parameters.notamSnapshotId
            lastParameters = parameters
            return {status: "NEEDS_INPUT", findings: ["CAMERA_REQUIRED"]}
        }
        function normalizeNotamSnapshot(parameters) {
            return { valid: !!parameters.notamSnapshotId, id: parameters.notamSnapshotId }
        }
    }
    QtObject {
        id: faaNmsClient
        property string environment: "STAGING"
        property string missionNotamSnapshotId: ""
        property double missionNotamSnapshotEpochS: 0
        property real missionNotamQueryLatitude: 0
        property real missionNotamQueryLongitude: 0
        property real missionNotamQueryRadiusM: 0
        property var missionNotamRecords: []
        property var notamRecords: []
        property string notamSnapshotId: "viewport"
        property int calls: 0
        property bool offline: false
        property var lastArea: null
        signal missionNotamQueryFinished(bool success, string message)
        signal notamQueryFinished(bool success, string message)
        function queryMissionNotams(lat, lon, radius) {
            ++calls
            lastArea = [lat, lon, radius]
            if (offline) missionNotamQueryFinished(false, "offline")
        }
        function publish() {
            missionNotamQueryLatitude = lastArea[0]
            missionNotamQueryLongitude = lastArea[1]
            missionNotamQueryRadiusM = lastArea[2] * 1852
            missionNotamSnapshotEpochS = Math.floor(Date.now() / 1000)
            missionNotamSnapshotId = "mission-" + calls
            missionNotamQueryFinished(true, "ok")
        }
    }
    QtObject {
        id: routes
        property string validationState: "VALIDATED"
        property var waypoints: [{waypointId: "A"}, {waypointId: "B"}]
        property var candidateSnapshots: [{routeId: "R", routeVersion: "1",
            missionId: screen.missionId, missionVersion: "1", calculationInputVersion: "c1"}]
        signal validationChanged()
        signal routeChanged()
        signal candidateSetChanged()
        function routeSnapshot() { return candidateSnapshots[0] }
    }
    QtObject {
        id: weather
        property bool decoderAvailable: true
        property int calls: 0
        property string snapshot: ""
        signal evaluationFinished(var result)
        function evaluateCandidates(products, candidates, model, start, profile, priorities, notams) {
            ++calls
            snapshot = notams.id
            return true
        }
    }
    Hmi.MainContent { id: screen; anchors.fill: parent }
    TestCase {
        name: "MissionSources"
        when: windowShown
        function find(item, key, value) {
            if (item[key] === value) return item
            for (const child of item.children) {
                const found = find(child, key, value)
                if (found) return found
            }
            return null
        }
        property var panel
        property var profile
        function initTestCase() {
            panel = find(screen, "manualValidationSucceeded", false)
            profile = find(screen, "weatherAcquisitionStatus", "NOT_REQUESTED")
            verify(panel && profile)
        }
        function init() {
            screen.activeTool = "MAP"
            screen.mt01CameraParameters = ({})
            screen.autoMissionModelJson = ""
            faaNmsClient.offline = false
            faaNmsClient.calls = 0
            faaNmsClient.missionNotamSnapshotId = ""
            mt01MappingBridge.calculations = 0
            profile.weatherAcquisitionStatus = "NOT_REQUESTED"
            screen.missionState = "MANUAL"
            screen.manualCompositionComplete = true
            screen.manualSelectedTemplateIds = ["MT-01"]
            screen.manualMissionModelJson = ""
        }
        function test_singleSet() {
            panel.setManualMissionRequested()
            panel.setManualMissionRequested()
            compare(faaNmsClient.calls, 1)
            verify(panel.manualValidationStarted)
            faaNmsClient.notamQueryFinished(true, "viewport")
            compare(mt01MappingBridge.calculations, 0)
            faaNmsClient.publish()
            faaNmsClient.missionNotamQueryFinished(true, "duplicate")
            compare(mt01MappingBridge.calculations, 1)
            compare(mt01MappingBridge.snapshot, "mission-1")
            verify(!screen.missionReady && !panel.manualValidationStarted)
            panel.setManualMissionRequested()
            compare(mt01MappingBridge.calculations, 2)
            compare(faaNmsClient.calls, 1)
            faaNmsClient.missionNotamSnapshotEpochS -= screen.missionNotamCacheSeconds
            panel.setManualMissionRequested()
            compare(faaNmsClient.calls, 2)
            faaNmsClient.publish()
            compare(mt01MappingBridge.snapshot, "mission-2")
        }
        function test_changedMission() {
            panel.setManualMissionRequested()
            manualGeometryBridge.geometryChanged()
            faaNmsClient.publish()
            compare(mt01MappingBridge.calculations, 0)
            compare(screen.manualModelValidationStatus, "NOT_CHECKED")
            faaNmsClient.missionNotamSnapshotId = ""
            panel.setManualMissionRequested()
            screen.missionState = "AUTO"
            faaNmsClient.publish()
            compare(screen.missionState, "AUTO")
            compare(mt01MappingBridge.calculations, 0)
        }
        function test_modeAndInputs() {
            panel.setManualMissionRequested()
            screen.activeTool = "VIRTUAL FLT"
            faaNmsClient.publish()
            compare(mt01MappingBridge.calculations, 0)
            verify(!screen.missionReady)
            screen.activeTool = "MAP"
            faaNmsClient.missionNotamSnapshotId = ""
            panel.setManualMissionRequested()
            screen.mt01CameraParameters = {profile: "changed"}
            faaNmsClient.publish()
            compare(mt01MappingBridge.calculations, 0)
            verify(screen.manualModelValidationStatus.includes("SET"))
        }
        function test_errorAndCoverage() {
            faaNmsClient.offline = true
            panel.setManualMissionRequested()
            compare(screen.pendingMissionNotams, null)
            verify(screen.manualModelValidationStatus.includes("offline"))
            faaNmsClient.offline = false
            panel.setManualMissionRequested()
            faaNmsClient.lastArea = [1, 2, 3]
            faaNmsClient.publish()
            compare(mt01MappingBridge.calculations, 0)
            verify(!panel.manualValidationStarted)
        }
        function test_virtualMapping() {
            screen.mt01CameraParameters = {cameraConfigurationId: "LIVE", intrinsicCalibrationVerified: true}
            screen.activeTool = "VIRTUAL FLT"
            screen.missionTemplateIds = ["MT-01"]
            screen.buildAutoDraft()
            const autoDraft = JSON.parse(screen.autoMissionModelJson)
            verify(autoDraft.missionId.endsWith("-VF"))
            compare(autoDraft.context.vehicleAssignments.length, 1)
            panel.setManualMissionRequested()
            const context = manualMissionModelAdapter.lastContext
            compare(context.executionMode, "VIRTUAL")
            compare(context.vehicleAssignments[0].vehicleId, autoDraft.context.vehicleAssignments[0].vehicleId)
            compare(context.equipmentAssignments[0].vehicleId, context.vehicleAssignments[0].vehicleId)
            compare(context.vehicleAssignments[0].referenceModelId, "DJI-MAVIC-3E")
            faaNmsClient.publish()
            compare(mt01MappingBridge.lastParameters.cameraConfigurationId, "DJI-MAVIC-3E-WIDE")
            verify(!mt01MappingBridge.lastParameters.intrinsicCalibrationVerified)
            verify(!screen.missionReady)
            screen.activeTool = "MAP"
            compare(screen.manualMissionModelJson, "")
            compare(screen.autoMissionModelJson, "")
            panel.setManualMissionRequested()
            compare(manualMissionModelAdapter.lastContext.vehicleAssignments.length, 0)
            compare(manualMissionModelAdapter.lastContext.equipmentAssignments.length, 0)
            compare(mt01MappingBridge.lastParameters.cameraConfigurationId, "LIVE")
        }
        function test_weatherResume() {
            screen.manualMissionModelJson = manualGeometryBridge.geometryJson
            profile.routeController = routes
            profile.weatherCalculationService = weather
            profile.uavModel = [{id: "T", performanceProfile: {vehicleId: "T", performanceVersion: "1"}}]
            profile.selectedUavIndex = 0
            profile.routeObjectivePriorities = ["TIME"]
            profile.weatherRequestRouteLineage = {candidates: routes.candidateSnapshots,
                selectedRouteId: "R", selectedRouteVersion: "1"}
            profile.weatherDownloadedFiles = [{filePath: "cached.grib2", manifest: {}}]
            profile.weatherMissionStartUtc = "2026-12-20T10:00:00Z"
            profile.weatherCoverageEndUtc = "2026-12-20T11:00:00Z"
            find(profile, "placeholder", "ETD / TAKEOFF UTC").text = profile.weatherMissionStartUtc
            const end = find(profile, "placeholder", "PLANNED END UTC")
            const buffer = find(end.parent.parent, "placeholder", "BUFFER m")
            profile.weatherAcquisitionStatus = "DOWNLOADS_READY_UNDECODED"
            profile.maybeEvaluateWeatherAutomatically()
            compare(faaNmsClient.calls, 0)
            end.text = profile.weatherCoverageEndUtc
            buffer.text = "6000"
            panel.setManualMissionRequested()
            buffer.editingFinished()
            compare(faaNmsClient.calls, 1, profile.weatherAcquisitionMessage)
            verify(faaNmsClient.lastArea[2] * 1852 >= 6000)
            compare(weather.calls, 0)
            faaNmsClient.publish()
            compare(weather.calls, 1)
            compare(mt01MappingBridge.calculations, 1)
            compare(mt01MappingBridge.snapshot, weather.snapshot)
            compare(weather.snapshot, "mission-1")
            buffer.text = "50"
            weather.evaluationFinished({weatherReady: true, trajectoryStatus: "FEASIBLE"})
            compare(weather.calls, 2)
            compare(profile.weatherAcquisitionStatus, "ASSESSING_WEATHER")
            compare(profile.weatherDownloadedFiles[0].filePath, "cached.grib2")
            compare(faaNmsClient.calls, 1)
            routes.validationState = "BLOCKED"
            weather.evaluationFinished({weatherReady: true, trajectoryStatus: "FEASIBLE"})
            compare(profile.weatherAcquisitionStatus, "STALE")
            verify(!screen.missionReady)
        }
    }
}
