import QtQuick
import QtCore
import "UavReferenceCatalog.js" as UavCatalog
import "SilRouteEditor.js" as SilEditor

Item {
    id: root
    property string missionId: ""
    property string missionModelJson: ""
    property var coverageBridge: null
    property var forecastAvailabilityService: null
    property var weatherDataService: null
    property var weatherCalculationService: null
    property var notamSnapshotBridge: null
    property var notamSnapshotParameters: ({})
    property var ensureMissionNotams: null
    property string assessedNotamKey: ""
    property var weatherAssessmentResult: ({})
    property var routeObjectivePriorities: []
    property bool applyingWeatherSelection: false
    property string weatherAcquisitionStatus: "NOT_REQUESTED"
    property string weatherAcquisitionMessage: ""
    property var weatherForecastPlan: ({})
    property var weatherForecastLeadHours: []
    property int weatherForecastLeadIndex: 0
    property bool weatherBatchDownloadActive: false
    property var weatherDownloadedFiles: []
    property var weatherRequestRouteLineage: ({ candidates: [], selectedRouteId: "", selectedRouteVersion: "" })
    property string weatherMissionStartUtc: ""
    property string weatherCoverageStartUtc: ""
    property string weatherCoverageEndUtc: ""
    // Operational reserve for wind-coupled ETA changes; not a regulatory validity period.
    property int weatherForecastMarginSeconds: 1800
    // GFS model cycles are issued at 00Z/06Z/12Z/18Z. Recheck once per cycle;
    // immutable GRIB products are reused from the verified SHA-256 cache when unchanged.
    property int weatherForecastRefreshIntervalMs: 6 * 60 * 60 * 1000
    // Retry only source availability/download failures; bounded to avoid endless
    // traffic when NOMADS is unavailable or the requested product cannot be served.
    property int weatherForecastRetryIntervalMs: 5 * 60 * 1000
    property int weatherForecastRetryLimit: 3
    property int weatherForecastRetryCount: 0
    property bool weatherForecastRetryPending: false
    property string weatherRequestEtdUtc: ""
    property real weatherRequestSpatialBufferM: 0
    property var lastWeatherCoverageResult: ({})
    onMissionModelJsonChanged: {
        root.resetWeatherSourceRetries()
        var acquisitionWasActive =
                weatherAcquisitionStatus === "CHECKING_FORECAST_AVAILABILITY"
                || weatherAcquisitionStatus === "DOWNLOADING"
                || weatherAcquisitionStatus === "ASSESSING_WEATHER"
        if (acquisitionWasActive) {
            invalidateWeatherAcquisition("MISSION_MODEL_CHANGED_WEATHER_REQUEST_INVALIDATED")
        } else {
            if (weatherAcquisitionStatus === "DOWNLOADS_READY_UNDECODED"
                    || weatherAcquisitionStatus === "WEATHER_ASSESSMENT_READY"
                    || weatherAcquisitionStatus === "WEATHER_ASSESSMENT_INFEASIBLE")
                invalidateWeatherAcquisition("MISSION_MODEL_CHANGED_WEATHER_REQUEST_INVALIDATED")
            maybeRequestWeatherAutomatically()
        }
    }
    onMissionIdChanged: {
        root.resetWeatherSourceRetries()
        if (weatherAcquisitionStatus === "CHECKING_FORECAST_AVAILABILITY"
                || weatherAcquisitionStatus === "DOWNLOADING"
                || weatherAcquisitionStatus === "ASSESSING_WEATHER"
                || weatherAcquisitionStatus === "DOWNLOADS_READY_UNDECODED"
                || weatherAcquisitionStatus === "WEATHER_ASSESSMENT_READY"
                || weatherAcquisitionStatus === "WEATHER_ASSESSMENT_INFEASIBLE")
            invalidateWeatherAcquisition("MISSION_ID_CHANGED_WEATHER_REQUEST_INVALIDATED")
        if (root.terrainDataService && root.visualTerrainProfileMissionId)
            root.terrainDataService.cancelMission(root.visualTerrainProfileMissionId)
        root.visualTerrainProfileSamples = []
        root.visualTerrainProfileSnapshotId = ""
        root.visualTerrainProfileRouteId = ""
        root.visualTerrainProfileRouteVersion = ""
        root.visualTerrainProfileInputVersion = ""
        root.visualTerrainProfileMissionId = ""
        root.visualTerrainProfileStatus = "WAITING_FOR_CANONICAL_ROUTE"
        Qt.callLater(root.requestVisualTerrainProfile)
    }

    Timer {
        id: weatherForecastRefreshTimer
        interval: root.weatherForecastRefreshIntervalMs
        repeat: false
        running: root.weatherAcquisitionStatus === "WEATHER_ASSESSMENT_READY"
                 || root.weatherAcquisitionStatus === "WEATHER_ASSESSMENT_INFEASIBLE"
        onTriggered: {
            root.invalidateWeatherAcquisition("GFS_MODEL_CYCLE_REVALIDATION_DUE")
            root.maybeRequestWeatherAutomatically()
        }
    }

    Timer {
        id: weatherForecastRetryTimer
        interval: root.weatherForecastRetryIntervalMs
        repeat: false
        running: root.weatherForecastRetryPending
        onTriggered: {
            root.weatherForecastRetryPending = false
            if (root.routeValidationState !== "VALIDATED") {
                root.weatherAcquisitionStatus = "STALE"
                root.weatherAcquisitionMessage =
                        "Повтор GFS отложен: маршрут больше не прошёл проверку"
                return
            }
            if (!root.maybeRequestWeatherAutomatically()
                    && root.weatherAcquisitionStatus === "STALE") {
                root.weatherAcquisitionMessage =
                        "Повтор GFS не запущен: проверьте исходные данные миссии и профиль БВС"
            }
        }
    }

    function resetWeatherSourceRetries() {
        root.weatherForecastRetryPending = false
        root.weatherForecastRetryCount = 0
    }

    function scheduleWeatherSourceRetry(reason) {
        if (root.weatherForecastRetryCount >= root.weatherForecastRetryLimit) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = String(reason)
                    + " · автоматические повторы исчерпаны ("
                    + root.weatherForecastRetryLimit + ")"
            return false
        }
        root.weatherForecastRetryCount += 1
        root.invalidateWeatherAcquisition("TRANSIENT_GFS_SOURCE_FAILURE")
        root.weatherForecastRetryPending = true
        root.weatherAcquisitionMessage = String(reason)
                + " · повтор " + root.weatherForecastRetryCount + "/"
                + root.weatherForecastRetryLimit + " через 5 мин"
        return true
    }

    readonly property string weatherCoverageStatus:
        lastWeatherCoverageResult && lastWeatherCoverageResult.valid === true
        ? "REQUEST_READY" : (lastWeatherCoverageResult && lastWeatherCoverageResult.errors
                            ? "BLOCKED" : "NOT_REQUESTED")

    function invalidateWeatherIfInputsChanged() {
        if (root.weatherRequestEtdUtc.length === 0)
            return false
        var currentEtd = weatherMissionStartInput.text.trim()
        var bufferText = weatherBufferInput.text.trim()
        var currentBuffer = bufferText.length > 0 ? Number(bufferText) : NaN
        var sameBuffer = Number.isFinite(currentBuffer)
                && Math.abs(currentBuffer - root.weatherRequestSpatialBufferM) < 1e-9
        if (currentEtd === root.weatherRequestEtdUtc && sameBuffer)
            return false
        var requestStates = [
            "CHECKING_FORECAST_AVAILABILITY", "DOWNLOADING", "ASSESSING_WEATHER",
            "DOWNLOADS_READY_UNDECODED", "WEATHER_ASSESSMENT_READY",
            "WEATHER_ASSESSMENT_INFEASIBLE", "BLOCKED"
        ]
        if (requestStates.indexOf(root.weatherAcquisitionStatus) >= 0) {
            root.invalidateWeatherAcquisition("MISSION_WEATHER_TIME_OR_BUFFER_CHANGED")
            return true
        }
        return false
    }

    function finishWeatherInputEdit() {
        root.resetWeatherSourceRetries()
        root.invalidateWeatherIfInputsChanged()
        root.maybeRequestWeatherAutomatically()
    }

    // Seed a stable, conservative one-sortie screening window for the sandbox.
    // This is not the final route-derived duration or an authorization.
    function seedVirtualMissionWindow() {
        // Representative sandbox assumption only; preserve explicit positive input.
        // Never use this default as a real-flight separation standard.
        var buffer = Number(notamSafetyBufferInput.text)
        if (!Number.isFinite(buffer) || buffer <= 0)
            notamSafetyBufferInput.text = "100"
        var now = Date.now()
        var start = Date.parse(weatherMissionStartInput.text.trim())
        if (!Number.isFinite(start) || start < now)
            start = now
        var end = Date.parse(notamMissionEndInput.text.trim())
        var minimumEnd = start + 45 * 60 * 1000
        if (!Number.isFinite(end) || end < minimumEnd)
            end = minimumEnd
        weatherMissionStartInput.text = new Date(start).toISOString().replace(/\.\d{3}Z$/, "Z")
        notamMissionEndInput.text = new Date(end).toISOString().replace(/\.\d{3}Z$/, "Z")
        root.invalidateWeatherIfInputsChanged()
        root.invalidateNotamRanking()
    }

    // Read-only UI projection; these bindings do not alter the NOTAM planning window.
    readonly property string plannedDepartureUtc: weatherMissionStartInput.text.trim()
    readonly property string plannedScreeningEndUtc: notamMissionEndInput.text.trim()
    readonly property var physicalCalculatedTiming: {
        if (!root.hasCanonicalRoute || root.routeValidationState !== "VALIDATED"
                || root.weatherAcquisitionStatus !== "WEATHER_ASSESSMENT_READY"
                || !root.routeLineageStillMatches()
                || root.weatherAssessmentResult.weatherReady !== true
                || root.weatherAssessmentResult.trajectoryStatus !== "FEASIBLE"
                || root.weatherMissionStartUtc !== root.plannedDepartureUtc) return null
        return SilEditor.calculatedSchedule(root.weatherMissionStartUtc,
            root.weatherAssessmentResult.totalTimeS, root.plannedScreeningEndUtc, false)
    }
    function notamPlanningInputs() {
        return {
            plannedMissionStartUtc: weatherMissionStartInput.text.trim(),
            plannedMissionEndUtc: notamMissionEndInput.text.trim(),
            notamSafetyBufferM: Number(notamSafetyBufferInput.text)
        }
    }

    function currentNotamKey() {
        return JSON.stringify([root.notamSnapshotParameters.notamSnapshotId,
                               root.notamPlanningInputs()])
    }

    // A change to NOTAM inputs invalidates the ranking, not the GRIB files.
    // If the worker is still running, its completion checks the key instead.
    function invalidateNotamRanking() {
        if (root.weatherAcquisitionStatus !== "WEATHER_ASSESSMENT_READY"
                && root.weatherAcquisitionStatus !== "WEATHER_ASSESSMENT_INFEASIBLE")
            return false
        root.weatherAssessmentResult = ({})
        root.weatherAcquisitionStatus = "DOWNLOADS_READY_UNDECODED"
        root.weatherAcquisitionMessage = "GFS загружен · изменились данные NOTAM"
        return true
    }

    onNotamSnapshotParametersChanged: {
        if (root.invalidateNotamRanking() && root.notamSnapshotParameters.notamSnapshotId)
            Qt.callLater(root.maybeEvaluateWeatherAutomatically)
    }

    function currentWeatherCandidateRoutes() {
        if (!root.routeController) return []
        // Weather optimization compares the optimizer's complete validated
        // candidate set. A highlighted/manual route is not a substitute.
        var candidates = root.routeController.candidateSnapshots || []
        return candidates
    }

    // The coverage envelope is the union of every candidate route, not only
    // the currently highlighted route.
    function buildWeatherCoverageRequest(validFromUtc, validToUtc, spatialBufferM, areaAltitudesAglM) {
        if (!root.coverageBridge || !root.routeController || !root.missionModelJson)
            return { valid: false, errors: ["MISSION_ROUTE_OR_WEATHER_BRIDGE_UNAVAILABLE"] }
        var routes = root.currentWeatherCandidateRoutes()
        if (routes.length === 0)
            return { valid: false, errors: ["VALIDATED_ROUTE_CANDIDATES_REQUIRED"] }
        var result = routes.length > 1 || (root.routeController.candidateSnapshots || []).length > 0
                ? root.coverageBridge.buildCoverageRequestForCandidates(
                      root.missionModelJson, routes, validFromUtc, validToUtc,
                      spatialBufferM, areaAltitudesAglM || [])
                : root.coverageBridge.buildCoverageRequest(
                      root.missionModelJson, routes[0], validFromUtc, validToUtc,
                      spatialBufferM, areaAltitudesAglM || [])
        root.lastWeatherCoverageResult = result
        return result
    }

    // Forecast coverage spans the longest candidate flight plus the operational
    // reserve. Every candidate is estimated from its own complete segment chain.
    function estimateWeatherWindow(etdUtc) {
        var routes = root.currentWeatherCandidateRoutes()
        var startMs = Date.parse(String(etdUtc || ""))
        var pattern = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/
        if (!pattern.test(String(etdUtc || "")) || !Number.isFinite(startMs) || routes.length === 0)
            return { valid: false, from: "", to: "", durationSeconds: 0, reason: "VALID_ETD_AND_CANONICAL_ROUTE_CANDIDATES_REQUIRED" }

        var selected = root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
                ? root.uavModel[root.selectedUavIndex] : null
        var profile = selected && selected.performanceProfile ? selected.performanceProfile : ({})
        var cruise = Number(profile.cruiseAirspeedMps)
        var climb = Number(profile.climbRateMps)
        var descent = Number(profile.descentRateMps)
        if (!profile || profile.validationState !== "VALIDATED"
                || profile.approvalState !== "APPROVED"
                || profile.validForMission !== true
                || !Number.isFinite(cruise) || cruise <= 0
                || !Number.isFinite(climb) || climb <= 0
                || !Number.isFinite(descent) || descent <= 0)
            return { valid: false, from: "", to: "", durationSeconds: 0, reason: "VALIDATED_APPROVED_UAV_PERFORMANCE_PROFILE_REQUIRED_FOR_WEATHER_WINDOW" }

        if ((root.routeController.candidateSnapshots || []).length > 0) {
            var priorities = root.routeObjectivePriorities || []
            var supportedPriorities = ["completion_time", "time", "fast",
                                       "energy", "endurance", "reserve"]
            if (!Array.isArray(priorities) || priorities.length === 0
                    || priorities.some(function(value) {
                        return supportedPriorities.indexOf(String(value)) < 0
                    }))
                return { valid: false, from: "", to: "", durationSeconds: 0,
                         reason: "EXPLICIT_SUPPORTED_OBJECTIVE_PRIORITIES_REQUIRED_FOR_CANDIDATE_RERANKING" }
            for (var s = 0; s < routes.length; ++s) {
                if (routes[s].flightSafetyValidationState !== "ALLOWED"
                        || String(routes[s].flightSafetyVehicleId || "") !== String(profile.vehicleId || "")
                        || String(routes[s].flightSafetyEnvelopeId || "").length === 0)
                    return { valid: false, from: "", to: "", durationSeconds: 0,
                             reason: "CANDIDATE_FLIGHT_SAFETY_EVIDENCE_MUST_MATCH_SELECTED_UAV" }
            }
        }

        var longestDuration = 0
        var routeVersions = []
        var earthRadius = 6371000
        var radians = Math.PI / 180
        for (var r = 0; r < routes.length; ++r) {
            var route = routes[r]
            var waypoints = route.waypoints || []
            var segments = route.segments || []
            if (waypoints.length < 2 || segments.length !== waypoints.length - 1)
                return { valid: false, from: "", to: "", durationSeconds: 0, reason: "COMPLETE_SEGMENTS_REQUIRED_FOR_EVERY_WEATHER_CANDIDATE" }
            var routeDuration = 0
            for (var i = 0; i < segments.length; ++i) {
                var from = waypoints[i]
                var to = waypoints[i + 1]
                var lonDifference = Number(to.longitudeDeg) - Number(from.longitudeDeg)
                if (Math.abs(lonDifference) > 180)
                    return { valid: false, from: "", to: "", durationSeconds: 0, reason: "ANTIMERIDIAN_ROUTE_WEATHER_UNSUPPORTED" }
                var lat1 = Number(from.latitudeDeg) * radians
                var lat2 = Number(to.latitudeDeg) * radians
                var lonDelta = lonDifference * radians
                var north = (lat2 - lat1) * earthRadius
                var east = lonDelta * Math.cos((lat1 + lat2) * 0.5) * earthRadius
                var horizontal = Math.hypot(north, east)
                var verticalDelta = Number(to.altitudeM) - Number(from.altitudeM)
                var segmentTime = horizontal / cruise
                if (verticalDelta > 0) segmentTime = Math.max(segmentTime, verticalDelta / climb)
                else if (verticalDelta < 0) segmentTime = Math.max(segmentTime, -verticalDelta / descent)
                if (!Number.isFinite(segmentTime) || segmentTime <= 0)
                    return { valid: false, from: "", to: "", durationSeconds: 0, reason: "CANDIDATE_SEGMENT_TIME_ESTIMATE_INVALID" }
                routeDuration += segmentTime
            }
            for (var taskIndex = 0; taskIndex < waypoints.length; ++taskIndex) {
                var taskPoint = waypoints[taskIndex]
                var hasTaskDuration = taskPoint.taskExecutionDurationS !== undefined
                        && taskPoint.taskExecutionDurationS !== null
                var hasTaskEnergy = taskPoint.taskExecutionEnergyWh !== undefined
                        && taskPoint.taskExecutionEnergyWh !== null
                if (hasTaskDuration !== hasTaskEnergy)
                    return { valid: false, from: "", to: "", durationSeconds: 0,
                             reason: "TASK_EXECUTION_DURATION_AND_ENERGY_MUST_BE_PAIRED" }
                if (hasTaskDuration) {
                    var taskDuration = Number(taskPoint.taskExecutionDurationS)
                    var taskEnergy = Number(taskPoint.taskExecutionEnergyWh)
                    if (!Number.isFinite(taskDuration) || taskDuration < 0
                            || !Number.isFinite(taskEnergy) || taskEnergy < 0)
                        return { valid: false, from: "", to: "", durationSeconds: 0,
                                 reason: "TASK_EXECUTION_METRICS_INVALID_FOR_WEATHER_WINDOW" }
                    routeDuration += taskDuration
                }
            }
            if (!Number.isFinite(routeDuration) || routeDuration <= 0)
                return { valid: false, from: "", to: "", durationSeconds: 0, reason: "CANDIDATE_ROUTE_DURATION_ESTIMATE_INVALID" }
            longestDuration = Math.max(longestDuration, routeDuration)
            routeVersions.push(String(route.routeId) + ":" + String(route.routeVersion))
        }

        if (!Number.isFinite(root.weatherForecastMarginSeconds)
                || root.weatherForecastMarginSeconds < 0)
            return { valid: false, from: "", to: "", durationSeconds: 0, reason: "WEATHER_FORECAST_MARGIN_INVALID" }
        var coveredSeconds = Math.ceil(longestDuration + root.weatherForecastMarginSeconds)
        var end = new Date(startMs + coveredSeconds * 1000)
        if (!Number.isFinite(end.getTime()))
            return { valid: false, from: "", to: "", durationSeconds: 0, reason: "MISSION_WEATHER_WINDOW_OVERFLOW" }
        return { valid: true, from: String(etdUtc), to: end.toISOString().replace(/\.\d{3}Z$/, "Z"),
                 durationSeconds: coveredSeconds, routeDurationSeconds: Math.ceil(longestDuration),
                 reserveSeconds: root.weatherForecastMarginSeconds, routeVersion: routeVersions.join("|") }
    }

    function invalidateWeatherAcquisition(reason) {
        // Cancellation can emit synchronous failure signals. Ignore those callbacks.
        root.weatherAcquisitionStatus = "STALE"
        root.weatherBatchDownloadActive = false
        if (root.forecastAvailabilityService
                && root.forecastAvailabilityService.state === "CHECKING_NOMADS")
            root.forecastAvailabilityService.cancel()
        if (root.weatherDataService
                && root.weatherDataService.state !== "IDLE"
                && root.weatherDataService.state !== "READY_UNDECODED")
            root.weatherDataService.cancelPending()
        root.weatherForecastLeadHours = []
        root.weatherForecastLeadIndex = 0
        root.weatherDownloadedFiles = []
        root.weatherAssessmentResult = ({})
        root.weatherForecastPlan = ({})
        root.lastWeatherCoverageResult = ({})
        root.weatherRequestRouteLineage = ({ candidates: [], selectedRouteId: "", selectedRouteVersion: "" })
        root.weatherRequestEtdUtc = ""
        root.weatherRequestSpatialBufferM = 0
        root.weatherMissionStartUtc = ""
        root.weatherCoverageStartUtc = ""
        root.weatherCoverageEndUtc = ""
        root.weatherAcquisitionMessage = reason || "MISSION_OR_ROUTE_CHANGED"
    }

    function requestMissionWeather(validFromUtc, validToUtc, spatialBufferM, areaAltitudesAglM, missionStartUtc) {
        // A fresh request supersedes any delayed retry; prevents overlapping requests
        // when the operator manually retries before the retry timer fires.
        root.weatherForecastRetryPending = false
        var utcPattern = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$/
        var fromMs = Date.parse(validFromUtc)
        var toMs = Date.parse(validToUtc)
        var startMs = Date.parse(missionStartUtc)
        if (!utcPattern.test(String(validFromUtc)) || !utcPattern.test(String(validToUtc))
                || !utcPattern.test(String(missionStartUtc))
                || !Number.isFinite(fromMs) || !Number.isFinite(toMs) || !Number.isFinite(startMs)
                || toMs < fromMs || startMs < fromMs || startMs > toMs
                || String(spatialBufferM).trim().length === 0
                || !Number.isFinite(Number(spatialBufferM)) || Number(spatialBufferM) <= 0) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "VALID_ETD_ROUTE_WINDOW_AND_POSITIVE_BUFFER_REQUIRED"
            return false
        }
        var estimatedWindow = root.estimateWeatherWindow(missionStartUtc)
        if (!estimatedWindow.valid || estimatedWindow.from !== validFromUtc
                || estimatedWindow.to !== validToUtc) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = estimatedWindow.reason || "WEATHER_WINDOW_MUST_MATCH_ETD_AND_PRIMARY_ROUTE"
            return false
        }
        var built = root.buildWeatherCoverageRequest(
                    validFromUtc, validToUtc, spatialBufferM, areaAltitudesAglM)
        if (!built || built.valid !== true) {
            root.weatherAcquisitionStatus = "BLOCKED"
            const reason = built && built.errors ? built.errors.join(", ") : "WEATHER_COVERAGE_REQUEST_INVALID"
            root.weatherAcquisitionMessage = reason.indexOf("NOAA_PROVIDER_LEVELS_DO_NOT_BRACKET_AGL") >= 0
                    ? "GFS не покрывает заданную высоту. Доступен ветер от 10 до 100 м над землёй."
                    : reason
            return false
        }
        if (!root.forecastAvailabilityService || !root.weatherDataService) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "WEATHER_SERVICES_UNAVAILABLE"
            return false
        }
        var routes = root.currentWeatherCandidateRoutes()
        var selectedRoute = root.routeController.routeSnapshot()
        var candidateLineage = []
        for (var i = 0; i < routes.length; ++i) {
            var route = routes[i]
            candidateLineage.push({
                missionId: route.missionId,
                missionVersion: route.missionVersion,
                routeId: route.routeId,
                routeVersion: route.routeVersion,
                calculationInputVersion: route.calculationInputVersion
            })
        }
        root.weatherRequestRouteLineage = {
            candidates: candidateLineage,
            selectedRouteId: selectedRoute.routeId,
            selectedRouteVersion: selectedRoute.routeVersion
        }
        root.weatherRequestEtdUtc = missionStartUtc
        root.weatherRequestSpatialBufferM = Number(spatialBufferM)
        root.weatherMissionStartUtc = missionStartUtc
        root.weatherCoverageStartUtc = validFromUtc
        root.weatherCoverageEndUtc = validToUtc
        root.weatherAcquisitionStatus = "CHECKING_FORECAST_AVAILABILITY"
        root.weatherAcquisitionMessage = "Проверка GFS: профиль БВС + длительность набора/снижения + 30 мин резерва"
        var accepted = root.forecastAvailabilityService.checkMissionForecast(
                    validFromUtc, validToUtc)
        if (!accepted) {
            if (root.weatherAcquisitionStatus !== "CHECKING_FORECAST_AVAILABILITY")
                return false
            root.scheduleWeatherSourceRetry(root.forecastAvailabilityService.lastError
                    || "GFS_AVAILABILITY_REQUEST_NOT_ACCEPTED")
            return false
        }
        return true
    }

    function maybeRequestWeatherAutomatically() {
        if (root.routeValidationState !== "VALIDATED"
                || (root.weatherAcquisitionStatus !== "NOT_REQUESTED"
                    && root.weatherAcquisitionStatus !== "STALE"))
            return false
        var etd = weatherMissionStartInput.text.trim()
        var bufferText = weatherBufferInput.text.trim()
        if (!etd || !bufferText || !Number.isFinite(Number(bufferText)) || Number(bufferText) <= 0)
            return false
        var window = root.estimateWeatherWindow(etd)
        var altitudes = root.requiredWeatherAltitudesAglM()
        if (!window.valid) {
            root.weatherAcquisitionMessage = window.reason || "WEATHER_WINDOW_ESTIMATE_FAILED"
            return false
        }
        if (altitudes.length === 0) {
            root.weatherAcquisitionMessage = "REQUIRED_AGL_ALTITUDE_LEVELS_MISSING"
            return false
        }
        return root.requestMissionWeather(window.from, window.to, Number(bufferText), altitudes, etd)
    }
    function requiredWeatherAltitudesAglM() {
        var values = []
        function addAltitude(value) {
            var altitude = Number(value)
            if (Number.isFinite(altitude) && altitude >= 0
                    && values.every(function(existing) { return Math.abs(existing - altitude) > 0.1 }))
                values.push(altitude)
        }
        var routes = root.currentWeatherCandidateRoutes()
        for (var r = 0; r < routes.length; ++r) {
            var waypoints = routes[r].waypoints || []
            for (var i = 0; i < waypoints.length; ++i) {
                var waypoint = waypoints[i]
                if (String(waypoint.altitudeReference || "") === "AGL")
                    addAltitude(waypoint.altitudeM)
            }
        }
        try {
            var mission = JSON.parse(root.missionModelJson)
            var geometries = mission.geometryObjects || mission.geometry_objects || []
            function collectAglCoordinates(node) {
                if (!Array.isArray(node)) return
                if (node.length >= 4 && typeof node[0] === "number"
                        && typeof node[1] === "number" && typeof node[2] === "number"
                        && String(node[3]).toUpperCase() === "AGL") {
                    addAltitude(node[2])
                    return
                }
                for (var j = 0; j < node.length; ++j)
                    collectAglCoordinates(node[j])
            }
            for (var g = 0; g < geometries.length; ++g)
                collectAglCoordinates(geometries[g].coordinates || geometries[g].geometry || [])
        } catch (error) {
            // Invalid mission JSON is rejected by the canonical coverage bridge.
        }
        values.sort(function(a,b) { return a-b })
        return values
    }

    function routeLineageStillMatches() {
        if (!root.routeController) return false
        var currentRoutes = root.currentWeatherCandidateRoutes()
        var expected = root.weatherRequestRouteLineage
        var expectedRoutes = expected && expected.candidates ? expected.candidates : []
        if (currentRoutes.length !== expectedRoutes.length) return false
        for (var i = 0; i < currentRoutes.length; ++i) {
            var current = currentRoutes[i]
            var prior = expectedRoutes[i]
            if (current.missionId !== prior.missionId
                    || current.missionVersion !== prior.missionVersion
                    || current.routeId !== prior.routeId
                    || current.routeVersion !== prior.routeVersion
                    || current.calculationInputVersion !== prior.calculationInputVersion)
                return false
        }
        var selected = root.routeController.routeSnapshot()
        return selected.routeId === expected.selectedRouteId
                && selected.routeVersion === expected.selectedRouteVersion
    }

    function evaluateWeatherRoute() {
        if (!root.weatherCalculationService || !root.routeController) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "WEATHER_CALCULATION_SERVICE_UNAVAILABLE"
            return false
        }
        if (root.weatherAcquisitionStatus !== "DOWNLOADS_READY_UNDECODED") {
            root.weatherAcquisitionMessage = "ALL_FORECAST_PRODUCTS_MUST_BE_DOWNLOADED_FIRST"
            return false
        }
        if (root.routeValidationState !== "VALIDATED" || !root.routeLineageStillMatches()) {
            root.invalidateWeatherAcquisition("ROUTE_CHANGED_BEFORE_WEATHER_ASSESSMENT")
            return false
        }
        var selected = root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
                ? root.uavModel[root.selectedUavIndex] : null
        var performanceProfile = selected && selected.performanceProfile
                ? selected.performanceProfile : ({})
        var products = root.weatherDownloadedFiles
        if (products.length === 0 || products.some(function(item) {
            return !item.filePath || !item.manifest
        })) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "DOWNLOADED_GRIB2_PRODUCTS_OR_MANIFESTS_MISSING"
            return false
        }
        var candidateSet = root.routeController.candidateSnapshots || []
        if (candidateSet.length === 0) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "OPTIMIZER_CANDIDATE_SET_REQUIRED_FOR_WEATHER_RERANKING"
            return false
        }
        var priorities = root.routeObjectivePriorities || []
        if (!Array.isArray(priorities) || priorities.length === 0) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "EXPLICIT_ROUTE_OBJECTIVE_PRIORITIES_REQUIRED_FOR_CANDIDATE_RERANKING"
            return false
        }
        if (!root.notamSnapshotBridge
                || typeof root.notamSnapshotBridge.normalizeNotamSnapshot !== "function") {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "NOTAM_SNAPSHOT_NORMALIZER_UNAVAILABLE"
            return false
        }
        var notamParameters = root.notamPlanningInputs()
        var notamStartMs = Date.parse(String(notamParameters.plannedMissionStartUtc || ""))
        var notamEndMs = Date.parse(String(notamParameters.plannedMissionEndUtc || ""))
        var weatherEndMs = Date.parse(String(root.weatherCoverageEndUtc || ""))
        var missionStartMs = Date.parse(String(root.weatherMissionStartUtc || ""))
        if (!Number.isFinite(notamStartMs) || !Number.isFinite(notamEndMs)
                || !Number.isFinite(weatherEndMs) || !Number.isFinite(missionStartMs)
                || notamEndMs < weatherEndMs || notamStartMs > missionStartMs) {
            root.weatherAcquisitionMessage = "GFS загружен · укажите окно NOTAM с окончанием не ранее " + root.weatherCoverageEndUtc
            return false
        }
        if (!Number.isFinite(notamParameters.notamSafetyBufferM) || notamParameters.notamSafetyBufferM <= 0) {
            root.weatherAcquisitionMessage = "GFS загружен · задайте положительный буфер NOTAM в метрах"
            return false
        }
        if (root.ensureMissionNotams) {
            root.weatherAcquisitionMessage = "GFS загружен · ожидание NOTAM для района миссии"
            if (!root.ensureMissionNotams()) return false
        }
        notamParameters = Object.assign({}, root.notamSnapshotParameters, notamParameters)
        var normalizedNotam = root.notamSnapshotBridge.normalizeNotamSnapshot(notamParameters)
        if (!normalizedNotam || normalizedNotam.valid !== true) {
            root.weatherAcquisitionMessage = normalizedNotam && normalizedNotam.errors
                    ? normalizedNotam.errors.join(", ") : "NOTAM_SNAPSHOT_NORMALIZATION_FAILED"
            return false
        }
        root.assessedNotamKey = root.currentNotamKey()
        var accepted = root.weatherCalculationService.evaluateCandidates(
                    products, candidateSet, root.missionModelJson,
                    root.weatherMissionStartUtc, performanceProfile, priorities, normalizedNotam)
        if (!accepted) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = root.weatherCalculationService.lastError
            return false
        }
        root.weatherAcquisitionStatus = "ASSESSING_WEATHER"
        root.weatherAcquisitionMessage = "Декодирование GFS U/V, QC и оценка ветра по времени прохождения маршрута"
        return true
    }

    function maybeEvaluateWeatherAutomatically() {
        if (root.weatherAcquisitionStatus !== "DOWNLOADS_READY_UNDECODED"
                || !root.weatherCalculationService
                || !root.weatherCalculationService.decoderAvailable)
            return false
        var selected = root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
                ? root.uavModel[root.selectedUavIndex] : null
        var profile = selected && selected.performanceProfile ? selected.performanceProfile : ({})
        if (!String(profile.vehicleId || "") || !String(profile.performanceVersion || "")) {
            root.weatherAcquisitionMessage = "GFS загружен · требуется профиль характеристик выбранного БПЛА"
            return false
        }
        return root.evaluateWeatherRoute()
    }
    function downloadNextWeatherForecast() {
        if (!root.routeLineageStillMatches()) {
            root.invalidateWeatherAcquisition("ROUTE_LINEAGE_CHANGED_BEFORE_WEATHER_DOWNLOAD")
            return
        }
        if (root.weatherForecastLeadHours.length === 0) {
            root.weatherAcquisitionStatus = "BLOCKED"
            root.weatherAcquisitionMessage = "GFS_FORECAST_LEAD_HOURS_EMPTY"
            return
        }
        if (root.weatherBatchDownloadActive)
            return

        root.weatherForecastLeadIndex = 0
        root.weatherBatchDownloadActive = true
        root.weatherAcquisitionStatus = "DOWNLOADING"
        root.weatherAcquisitionMessage =
                "Загрузка общего набора GFS · " + root.weatherForecastLeadHours.length + " сроков"
        var started = root.weatherDataService.requestWindProducts(
                    root.weatherForecastPlan, root.lastWeatherCoverageResult.request)
        if (!started && root.weatherBatchDownloadActive) {
            root.weatherBatchDownloadActive = false
            if (root.weatherDataService.state === "BLOCKED") {
                root.weatherAcquisitionStatus = "BLOCKED"
                root.weatherAcquisitionMessage = root.weatherDataService.lastError
                return
            }
            root.scheduleWeatherSourceRetry(root.weatherDataService.lastError
                    || "GFS_BATCH_DOWNLOAD_NOT_ACCEPTED")
        }
    }

    Connections {
        target: root.forecastAvailabilityService
        enabled: target !== null
        function onPlanReady(plan) {
            if (root.weatherAcquisitionStatus !== "CHECKING_FORECAST_AVAILABILITY")
                return
            if (String(plan.mission_start_utc || "") !== root.weatherCoverageStartUtc
                    || String(plan.mission_end_utc || "") !== root.weatherCoverageEndUtc
                    || !root.routeLineageStillMatches()) {
                root.invalidateWeatherAcquisition("STALE_GFS_AVAILABILITY_RESULT")
                return
            }
            root.weatherForecastPlan = plan
            root.weatherForecastLeadHours = plan.forecast_lead_hours || []
            root.weatherForecastLeadIndex = 0
            root.weatherDownloadedFiles = []
            root.downloadNextWeatherForecast()
        }
        function onCheckFailed(reason, diagnostics) {
            if (root.weatherAcquisitionStatus !== "CHECKING_FORECAST_AVAILABILITY")
                return
            root.scheduleWeatherSourceRetry(String(reason))
        }
    }

    Connections {
        target: root.weatherDataService
        enabled: target !== null
        function onForecastBatchReady(filePaths, manifests) {
            if (!root.weatherBatchDownloadActive
                    || root.weatherAcquisitionStatus !== "DOWNLOADING")
                return
            root.weatherBatchDownloadActive = false
            if (!root.routeLineageStillMatches()) {
                root.invalidateWeatherAcquisition("ROUTE_LINEAGE_CHANGED_DURING_WEATHER_BATCH_DOWNLOAD")
                return
            }
            if (!filePaths || !manifests
                    || filePaths.length !== root.weatherForecastLeadHours.length
                    || manifests.length !== root.weatherForecastLeadHours.length) {
                root.weatherAcquisitionStatus = "BLOCKED"
                root.weatherAcquisitionMessage = "GFS_BATCH_RESULT_COUNT_MISMATCH"
                return
            }
            var products = []
            for (var i = 0; i < filePaths.length; ++i) {
                if (!filePaths[i] || !manifests[i]) {
                    root.weatherAcquisitionStatus = "BLOCKED"
                    root.weatherAcquisitionMessage = "GFS_BATCH_PRODUCT_OR_MANIFEST_MISSING"
                    return
                }
                products.push({
                    forecastHour: root.weatherForecastLeadHours[i],
                    filePath: filePaths[i],
                    manifest: manifests[i]
                })
            }
            root.weatherDownloadedFiles = products
            root.weatherForecastLeadIndex = root.weatherForecastLeadHours.length
            root.weatherAcquisitionStatus = "DOWNLOADS_READY_UNDECODED"
            root.weatherAcquisitionMessage =
                    "Все сроки GFS загружены · проверены кэш и манифесты · подготовка декодирования"
            root.maybeEvaluateWeatherAutomatically()
        }
        function onForecastBatchFailed(reason, completedFilePaths) {
            if (root.weatherAcquisitionStatus !== "DOWNLOADING")
                return
            root.weatherBatchDownloadActive = false
            root.scheduleWeatherSourceRetry(String(reason))
        }
        function onForecastReady(filePath, manifest) {
            if (root.weatherBatchDownloadActive)
                return
            if (root.weatherAcquisitionStatus !== "DOWNLOADING")
                return
            if (!root.routeLineageStillMatches()) {
                root.invalidateWeatherAcquisition("ROUTE_LINEAGE_CHANGED_DURING_WEATHER_DOWNLOAD")
                return
            }
            root.weatherDownloadedFiles = root.weatherDownloadedFiles.concat([{
                forecastHour: root.weatherForecastLeadHours[root.weatherForecastLeadIndex],
                filePath: filePath,
                manifest: manifest
            }])
            root.weatherForecastLeadIndex += 1
            root.downloadNextWeatherForecast()
        }
        function onDownloadFailed(reason) {
            if (root.weatherAcquisitionStatus === "DOWNLOADING")
                root.scheduleWeatherSourceRetry(String(reason))
        }
    }

    Connections {
        target: root.routeController
        enabled: target !== null
        function onRouteChanged() {
            root.resetWeatherSourceRetries()
            if (!root.applyingWeatherSelection
                    && (root.weatherAcquisitionStatus === "CHECKING_FORECAST_AVAILABILITY"
                    || root.weatherAcquisitionStatus === "DOWNLOADING"
                    || root.weatherAcquisitionStatus === "ASSESSING_WEATHER"
                    || root.weatherAcquisitionStatus === "DOWNLOADS_READY_UNDECODED"
                    || root.weatherAcquisitionStatus === "WEATHER_ASSESSMENT_READY"
                    || root.weatherAcquisitionStatus === "WEATHER_ASSESSMENT_INFEASIBLE"))
                root.invalidateWeatherAcquisition("ROUTE_CHANGED_WEATHER_REQUEST_INVALIDATED")
        }
        function onCandidateSetChanged() {
            root.resetWeatherSourceRetries()
            if (!root.applyingWeatherSelection
                    && (root.weatherAcquisitionStatus === "CHECKING_FORECAST_AVAILABILITY"
                        || root.weatherAcquisitionStatus === "DOWNLOADING"
                        || root.weatherAcquisitionStatus === "ASSESSING_WEATHER"
                        || root.weatherAcquisitionStatus === "DOWNLOADS_READY_UNDECODED"
                        || root.weatherAcquisitionStatus === "WEATHER_ASSESSMENT_READY"
                        || root.weatherAcquisitionStatus === "WEATHER_ASSESSMENT_INFEASIBLE"))
                root.invalidateWeatherAcquisition("CANDIDATE_SET_CHANGED_WEATHER_REQUEST_INVALIDATED")
        }
        function onValidationChanged() {
            root.maybeRequestWeatherAutomatically()
        }
    }

    Connections {
        target: root.weatherCalculationService
        enabled: target !== null
        function onEvaluationFinished(result) {
            if (root.weatherAcquisitionStatus !== "ASSESSING_WEATHER")
                return
            if (root.routeValidationState !== "VALIDATED" || !root.routeLineageStillMatches()) {
                root.invalidateWeatherAcquisition("ROUTE_CHANGED_DURING_WEATHER_ASSESSMENT")
                return
            }
            if (root.assessedNotamKey !== root.currentNotamKey()) {
                root.weatherAcquisitionStatus = "DOWNLOADS_READY_UNDECODED"
                root.maybeEvaluateWeatherAutomatically()
                return
            }
            root.weatherAssessmentResult = result
            if (result.weatherReady === true && result.trajectoryStatus === "FEASIBLE") {
                if (String(result.selectedCandidateId || "").length > 0
                        && (root.routeController.candidateSnapshots || []).length > 0) {
                    root.applyingWeatherSelection = true
                    var selectedOk = root.routeController.selectCandidate(String(result.selectedCandidateId))
                    root.applyingWeatherSelection = false
                    if (!selectedOk) {
                        root.weatherAcquisitionStatus = "BLOCKED"
                        root.weatherAcquisitionMessage = "WEATHER_SELECTED_CANDIDATE_COULD_NOT_BE_RESTORED"
                        return
                    }
                    var expectedLineage = root.weatherRequestRouteLineage
                    expectedLineage.selectedRouteId = root.routeController.routeId
                    expectedLineage.selectedRouteVersion = root.routeController.routeVersion
                    root.weatherRequestRouteLineage = expectedLineage
                }
                root.weatherForecastRetryCount = 0
                root.weatherForecastRetryPending = false
                root.weatherAcquisitionStatus = "WEATHER_ASSESSMENT_READY"
                root.weatherAcquisitionMessage = "Оценка ветра завершена · выбран " +
                        String(result.selectedCandidateId || root.routeController.routeId) + " · " +
                        Number(result.totalTimeS).toFixed(0) + " с · " +
                        Number(result.totalEnergyWh).toFixed(1) + " Wh"
            } else if (result.weatherReady === true) {
                root.weatherAcquisitionStatus = "WEATHER_ASSESSMENT_INFEASIBLE"
                root.weatherAcquisitionMessage = "Ветровые данные декодированы, но расчётная траектория недопустима"
            } else {
                root.weatherAcquisitionStatus = "BLOCKED"
                root.weatherAcquisitionMessage = String(result.weatherError || "WEATHER_ASSESSMENT_FAILED")
            }
        }
    }

    // Shared authoritative route model; local profile data is presentation-only.
    property var routeController: null
    property var terrainDataService: null
    property string terrainApiKey: ""
    property string terrainCredentialSource: "MISSING"
    onTerrainApiKeyChanged: {
        Qt.callLater(root.requestVisualTerrainProfile)
        Qt.callLater(root.refreshTransit)
    }
    onTerrainDataServiceChanged: Qt.callLater(root.requestVisualTerrainProfile)
    property var visualTerrainProfileSamples: []
    property string visualTerrainProfileSnapshotId: ""
    property string visualTerrainProfileStatus: "NOT_REQUESTED"
    property string visualTerrainProfileRouteId: ""
    property string visualTerrainProfileRouteVersion: ""
    property string visualTerrainProfileInputVersion: ""
    property string visualTerrainProfileMissionId: ""
    // Terrain samples are supplied by the shared terrain-data pipeline.
    // Each sample: { progress: 0..1, elevationM, snapshotId }.
    // They are display-only and must match the canonical route terrain snapshot.
    property var terrainProfileSamples: []
    property string terrainProfileSnapshotId: ""
    property string terrainProfileVerticalDatum: ""
    property string terrainProfileSourceLabel: ""

    property var simulationPreview: null
    property var transitSketch: null
    property var transitService: null
    readonly property var transitInput: {
        var preview = root.simulationPreview
        if (!preview || String(preview.missionId) !== root.missionId
                || root.validatedTerrainProfileSamples.length >= 2 || !root.terrainApiKey) return null
        var following = root.terrainFollowingProfile
        return SilEditor.transitRequest(preview,root.transitSketch,root.virtualPerformanceReference,{
            missionId:root.visualTerrainProfileMissionId, routeId:root.visualTerrainProfileRouteId,
            routeVersion:root.visualTerrainProfileRouteVersion, inputVersion:root.visualTerrainProfileInputVersion,
            snapshotId:root.visualTerrainProfileSnapshotId, status:root.visualTerrainProfileStatus,
            followingStatus:following ? following.status : "", samples:root.visualTerrainProfileSamples
        },following)
    }
    readonly property string transitKey: root.transitInput ? root.transitInput.key : ""
    onTransitKeyChanged: Qt.callLater(root.refreshTransit)
    onTransitServiceChanged: Qt.callLater(root.refreshTransit)
    function refreshTransit() {
        if (root.transitService) root.transitService.request(root.transitInput || ({}),root.terrainApiKey)
    }
    readonly property var transitResult: root.transitService && root.transitInput
        && root.transitService.result.key === root.transitKey ? root.transitService.result : null
    readonly property var transitPlan: SilEditor.currentTransit(root.transitInput,root.transitResult)
    readonly property string transitSummary: {
        var plan = root.transitPlan
        if (!root.transitSketch) return "НЕ ЗАДАНА ПЛОЩАДКА"
        if (!plan) {
            var code = !root.transitInput || !root.transitService ? "INVALID_INPUT"
                : root.transitResult ? root.transitResult.status : "LOADING"
            return SilEditor.transitReason(code === "CANDIDATE" ? "INVALID_INPUT" : code)
        }
        function label(leg) {
            return (leg.distanceM/1000).toFixed(2) + " км / " + leg.transitionAglM.toFixed(1)
                   + " м" + (leg.raisedForBuildings ? " ↑ здания" : "")
        }
        return "SIL · взлёт " + label(plan.departure) + " · возврат " + label(plan.recovery)
                + " · AGL над площадкой · только DEM и здания"
    }
    property var virtualPerformanceReference: null
    property var localReplayPosition: null
    onVisibleChanged: if (root.visible && profileCanvas) profileCanvas.requestPaint()
    // A scenario estimate, never passed to the canonical controller or readiness gates.
    readonly property var virtualRoutePerformance: {
        var preview = root.simulationPreview
        if (!preview || String(preview.missionId) !== root.missionId) return null
        var following = root.terrainFollowingProfile
        var currentTerrain = following && following.status === "CANDIDATE"
                && root.visualTerrainProfileRouteId === String(preview.routeId)
                && root.visualTerrainProfileRouteVersion === String(preview.routeVersion)
                && root.visualTerrainProfileInputVersion === String(preview.calculationInputVersion)
                && root.visualTerrainProfileMissionId === String(preview.missionId)
        return SilEditor.estimateVirtualRoutePerformance(preview, root.virtualPerformanceReference,
                                                         currentTerrain ? following.speedMps : null,root.transitPlan)
    }
    onVirtualRoutePerformanceChanged: Qt.callLater(root.rebuildTableRows)
    property var simulationLateralAlternatives: []
    property string lateralStatus: ""
    property string lateralAttemptedVersion: ""
    property var pendingLateralAlternative: null
    property var lateralHandoff: null
    signal lateralAlternativeAccepted(string baseVersion, var alternative)

    function tryLateralAlternative(version, status) {
        var base = root.simulationPreview
        if (!base || base.manualDraft || String(base.routeVersion) !== String(version)
                || root.pendingLateralAlternative || root.lateralAttemptedVersion === String(version)
                || (status !== "SPEED_CONFLICT" && status !== "DURATION_CONFLICT"))
            return
        root.lateralAttemptedVersion = String(version)
        var choices = root.simulationLateralAlternatives || []
        if (!choices.length) {
            root.lateralStatus = "ОБХОД НЕ НАЙДЕН"
            return
        }
        // Only a fully regenerated coverage candidate produced by the bridge,
        // never an arbitrary waypoint displacement or an edited/accepted route.
        var alt = choices[0]
        if (!alt || alt.manualDraft || String(alt.routeId) !== String(base.routeId)
                || String(alt.missionId) !== String(base.missionId)
                || String(alt.missionVersion) !== String(base.missionVersion)
                || String(alt.routeVersion) === String(base.routeVersion)
                || String(alt.generatorId) !== "MT01-SIL-PREVIEW"
                || !alt.terrainFollowing || !base.terrainFollowing
                || Number(alt.terrainFollowing.targetAglM) !== Number(base.terrainFollowing.targetAglM)
                || !alt.environmentSnapshotRefs || !base.environmentSnapshotRefs
                || String(alt.environmentSnapshotRefs.airspaceSnapshotId || "")
                    !== String(base.environmentSnapshotRefs.airspaceSnapshotId || "")
                || !root.terrainDataService || !root.terrainApiKey) {
            root.lateralStatus = "ОБХОД НЕ НАЙДЕН"
            return
        }
        root.pendingLateralAlternative = {baseVersion:String(version), route:alt}
        root.lateralStatus = "ПРОВЕРКА ПОПЕРЕЧНОГО МАРШРУТА"
        if (!root.terrainDataService.requestVisualProfileForRoute(alt, 14, root.terrainApiKey)) {
            root.pendingLateralAlternative = null
            root.lateralStatus = "ОБХОД НЕ НАЙДЕН"
        }
    }

    function validVisualSamples(samples) {
        if (!Array.isArray(samples) || samples.length < 2)
            return false
        var snapshotId = String(samples[0].snapshotId || "")
        if (!snapshotId.startsWith("MAPTILER-VISUAL-SHA256:"))
            return false
        for (var i = 0; i < samples.length; ++i) {
            if (!Number.isFinite(Number(samples[i].elevationM))
                    || !Number.isFinite(Number(samples[i].progress))
                    || String(samples[i].snapshotId || "") !== snapshotId
                    || String(samples[i].evidenceClass || "") !== "VISUAL_ONLY")
                return false
        }
        return true
    }

    function acceptLateralSamples(samples) {
        if (!root.validVisualSamples(samples))
            return false
        var speed = Number(samples[0].followingSpeedMps), duration = Number(samples[0].followingDurationS)
        if (!Number.isFinite(speed) || speed <= 0 || !Number.isFinite(duration) || duration <= 0)
            return false
        for (var i = 0; i < samples.length; ++i) {
            if (samples[i].terrainFollowingStatus !== "CANDIDATE"
                    || !Number.isFinite(samples[i].followingElevationM)
                    || !Number.isFinite(samples[i].followingSlope)
                    || !Number.isFinite(samples[i].distanceM))
                return false
        }
        return true
    }

    property string selectedWaypointId: ""
    property string routeEditStatus: ""
    signal waypointSelected(string version, string waypointId, bool preview)
    signal previewEditRequested(string version, var operation)
    function selectProfilePoint(index) {
        if (index < 0 || index >= routeModel.count) return
        var version = root.simulationPreview ? root.simulationPreview.routeVersion
                    : root.routeController ? root.routeController.routeVersion : ""
        root.waypointSelected(String(version), String(routeModel.get(index).pointName), !!root.simulationPreview)
    }
    function editProfileAltitude(index, altitude) {
        if (index < 0 || index >= routeModel.count || !Number.isFinite(altitude)) return
        var id = String(routeModel.get(index).pointName)
        if (root.simulationPreview) {
            root.previewEditRequested(String(root.simulationPreview.routeVersion),
                                      {kind:"altitude",id:id,altitude:altitude})
        } else if (root.hasCanonicalRoute) {
            root.routeController.editWaypointAltitude(id, altitude)
        }
    }
    function syncWaypointSelection() {
        if (!routeTable || !profileCanvas) return
        for (var i = 0; i < root.tableRows.length; ++i) {
            if (String(root.tableRows[i].pointName) === root.selectedWaypointId) {
                routeTable.currentIndex = i
                routeTable.positionViewAtIndex(i, ListView.Contain)
                var p = Number(root.tableRows[i].progress)
                if (Number.isFinite(p) && (root.profileFraction(p) < 0 || root.profileFraction(p) > 1))
                    root.setProfileView(root.profileZoom, root.fullProgress(p) - 0.5 / root.profileZoom)
                break
            }
        }
        profileCanvas.requestPaint()
    }
    onSelectedWaypointIdChanged: root.syncWaypointSelection()
    onSimulationPreviewChanged: {
        var next = root.simulationPreview
        var handoff = root.lateralHandoff
        root.lateralHandoff = null
        root.pendingLateralAlternative = null
        if (handoff && next && String(next.routeId) === String(handoff.route.routeId)
                && String(next.routeVersion) === String(handoff.route.routeVersion)
                && String(next.calculationInputVersion) === String(handoff.route.calculationInputVersion)
                && String(next.missionId) === String(handoff.route.missionId)) {
            root.visualTerrainProfileRouteId = String(next.routeId)
            root.visualTerrainProfileRouteVersion = String(next.routeVersion)
            root.visualTerrainProfileInputVersion = String(next.calculationInputVersion)
            root.visualTerrainProfileMissionId = String(next.missionId)
            root.visualTerrainProfileSamples = handoff.samples
            root.visualTerrainProfileSnapshotId = String(handoff.samples[0].snapshotId)
            root.visualTerrainProfileStatus = "READY_VISUAL_ONLY"
            root.lateralStatus = "ПОПЕРЕЧНЫЙ МАРШРУТ ВЫБРАН"
            Qt.callLater(function() { root.syncFromCanonicalRoute() })
            return
        }
        root.lateralStatus = ""
        root.lateralAttemptedVersion = ""
        if (root.terrainDataService && root.visualTerrainProfileMissionId)
            root.terrainDataService.cancelMission(root.visualTerrainProfileMissionId)
        root.visualTerrainProfileSamples = []
        root.visualTerrainProfileSnapshotId = ""
        root.visualTerrainProfileStatus = ""
        Qt.callLater(function() {
            root.syncFromCanonicalRoute()
            root.requestVisualTerrainProfile()
        })
    }

    // Negative findings can reject a preview; positive visual results never
    // grant READY, flight release or a qualified DEM validation.
    readonly property var visualTerrainScreen: {
        var samples = root.visualTerrainProfileSamples
        if (!root.simulationPreview || samples.length < 2)
            return null
        var minimum = Infinity
        var intersection = false
        var below = false
        var conflictSegments = {}
        for (var i = 0; i < samples.length; ++i) {
            var p = samples[i]
            if (typeof p.visualClearanceM !== "number"
                    || !Number.isFinite(p.visualClearanceM)
                    || !Number.isFinite(p.visualTrajectoryElevationM))
                return null
            minimum = Math.min(minimum, p.visualClearanceM)
            intersection = intersection || p.visualIntersection === true
            below = below || p.visualBelowMinimum === true
            var segment = Number(p.segmentIndex)
            if (Number.isInteger(segment) && segment >= 0) {
                if (p.visualIntersection === true)
                    conflictSegments[segment] = "intersection"
                else if (p.visualBelowMinimum === true && !conflictSegments[segment])
                    conflictSegments[segment] = "shortfall"
            }
        }
        return {minimumM: minimum, intersection: intersection, belowMinimum: below,
                conflictSegments: conflictSegments}
    }

    readonly property var terrainFollowingProfile: {
        var samples = root.visualTerrainProfileSamples
        if (!root.simulationPreview || samples.length < 2)
            return null
        var status = String(samples[0].terrainFollowingStatus || "")
        if (!status)
            return null
        if (status !== "CANDIDATE")
            return {status: status}
        var speed = Number(samples[0].followingSpeedMps)
        var duration = Number(samples[0].followingDurationS)
        if (!Number.isFinite(speed) || speed <= 0 || !Number.isFinite(duration) || duration <= 0)
            return {status: "INVALID_INPUT"}
        for (var i = 0; i < samples.length; ++i) {
            var p = samples[i]
            if (p.terrainFollowingStatus !== "CANDIDATE"
                    || !Number.isFinite(p.followingElevationM)
                    || !Number.isFinite(p.followingSlope)
                    || !Number.isFinite(p.distanceM))
                return {status: "INVALID_INPUT"}
        }
        return {status: status, speedMps: speed, durationS: duration}
    }

    function terrainFollowingStatusText() {
        var plan = root.terrainFollowingProfile
        if (!plan) {
            var state = root.visualTerrainProfileStatus
            if (state.startsWith("FAILED") || state.startsWith("REQUEST_REJECTED")
                    || state === "MAPTILER_CREDENTIAL_NOT_CONFIGURED"
                    || state === "SERVICE_OR_ROUTE_UNAVAILABLE")
                return "ОГИБАНИЕ ЗАБЛОКИРОВАНО · НЕТ ДАННЫХ РЕЛЬЕФА"
            return "ОГИБАНИЕ · ОЖИДАНИЕ ДАННЫХ РЕЛЬЕФА"
        }
        if (plan.status === "CANDIDATE")
            return "ОГИБАНИЕ · " + plan.speedMps.toFixed(1) + " м/с · "
                   + (plan.durationS / 60).toFixed(1) + " мин · ПРЕДВАРИТЕЛЬНО"
                   + (root.lateralStatus ? " · " + root.lateralStatus : "")
        var reason = plan.status === "SPEED_CONFLICT" ? "ВЕРТИКАЛЬНАЯ ДИНАМИКА"
                   : plan.status === "DURATION_CONFLICT" ? "ЛИМИТ ВРЕМЕНИ"
                   : plan.status === "ALTITUDE_CONFLICT" ? "ЛИМИТ ВЫСОТЫ"
                   : plan.status === "MAPPING_ALTITUDE_CONFLICT" ? "ТРЕБУЕТСЯ ПЕРЕРАСЧЁТ GSD/ПОКРЫТИЯ" : "НЕТ ДОСТАТОЧНЫХ ДАННЫХ"
        return "ОГИБАНИЕ ЗАБЛОКИРОВАНО · " + reason
               + (root.lateralStatus ? " · " + root.lateralStatus : "")
    }

    function requestVisualTerrainProfile() {
        var raw = root.simulationPreview || (root.routeController
                && typeof root.routeController.routeSnapshot === "function"
                ? root.routeController.routeSnapshot() : null)
        var snapshot = SilEditor.normalizeRoute(raw)
        if (!root.terrainDataService || !snapshot || !snapshot.routeId || !snapshot.routeVersion
                || !snapshot.calculationInputVersion
                || String(snapshot.missionId || "") !== String(root.missionId)) {
            root.visualTerrainProfileSamples = []
            root.visualTerrainProfileSnapshotId = ""
            root.visualTerrainProfileStatus = !root.terrainDataService ? "TERRAIN_SERVICE_UNAVAILABLE"
                : !raw ? "WAITING_FOR_ROUTE"
                : !snapshot ? "INVALID_ROUTE_WAYPOINTS"
                : String(raw.missionId || "") !== String(root.missionId) ? "ROUTE_MISSION_MISMATCH"
                : "ROUTE_LINEAGE_INCOMPLETE"
            return
        }
        var nextRouteId = String(snapshot.routeId)
        var nextRouteVersion = String(snapshot.routeVersion)
        var nextInputVersion = String(snapshot.calculationInputVersion || "")
        var nextMissionId = String(snapshot.missionId || root.missionId)
        if (root.visualTerrainProfileRouteId === nextRouteId
                && root.visualTerrainProfileRouteVersion === nextRouteVersion
                && root.visualTerrainProfileInputVersion === nextInputVersion
                && root.visualTerrainProfileMissionId === nextMissionId
                && (root.visualTerrainProfileStatus === "ACQUIRING_VISUAL_TERRAIN"
                    || root.visualTerrainProfileStatus === "READY_VISUAL_ONLY"))
            return
        root.visualTerrainProfileSamples = []
        root.visualTerrainProfileSnapshotId = ""
        root.visualTerrainProfileRouteId = nextRouteId
        root.visualTerrainProfileRouteVersion = nextRouteVersion
        root.visualTerrainProfileInputVersion = nextInputVersion
        root.visualTerrainProfileMissionId = nextMissionId
        if (!root.terrainApiKey) {
            root.visualTerrainProfileStatus = "MAPTILER_CREDENTIAL_NOT_CONFIGURED"
            return
        }
        root.visualTerrainProfileStatus = "ACQUIRING_VISUAL_TERRAIN"
        if (!root.terrainDataService.requestVisualProfileForRoute(snapshot, 14, root.terrainApiKey))
            root.visualTerrainProfileStatus = "REQUEST_REJECTED: "
                    + String(root.terrainDataService.lastError || "UNKNOWN")
    }

    Connections {
        target: root.terrainDataService
        enabled: target !== null
        function onMissionVisualProfileReady(missionId, routeId, routeVersion,
                                             calculationInputVersion, samples) {
            samples = SilEditor.toArray(samples)
            var pending = root.pendingLateralAlternative
            if (pending && String(missionId) === String(pending.route.missionId)
                    && String(routeId) === String(pending.route.routeId)
                    && String(routeVersion) === String(pending.route.routeVersion)
                    && String(calculationInputVersion) === String(pending.route.calculationInputVersion)) {
                root.pendingLateralAlternative = null
                if (root.simulationPreview && !root.simulationPreview.manualDraft
                        && String(root.simulationPreview.routeVersion) === pending.baseVersion
                        && root.acceptLateralSamples(samples)) {
                    root.lateralHandoff = {route:pending.route, samples:samples}
                    root.lateralAlternativeAccepted(pending.baseVersion,pending.route)
                    // Allow QML's binding update to consume the result on the new revision.
                    Qt.callLater(function() {
                        if (root.lateralHandoff && root.lateralHandoff.route === pending.route) {
                            root.lateralHandoff = null
                            root.lateralStatus = "ОБХОД НЕ НАЙДЕН"
                        }
                    })
                } else {
                    root.lateralStatus = "ОБХОД НЕ НАЙДЕН"
                }
                return
            }
            if (String(missionId) !== root.visualTerrainProfileMissionId
                    || String(routeId) !== root.visualTerrainProfileRouteId
                    || String(routeVersion) !== root.visualTerrainProfileRouteVersion)
                return
            var current = root.simulationPreview || (root.routeController && root.routeController.routeSnapshot
                    ? root.routeController.routeSnapshot() : null)
            if (!current || String(current.routeId) !== String(routeId)
                    || String(current.routeVersion) !== String(routeVersion)
                    || String(current.calculationInputVersion || "") !== String(calculationInputVersion || ""))
                return
            if (!Array.isArray(samples) || samples.length < 2) {
                root.visualTerrainProfileSamples = []
                root.visualTerrainProfileSnapshotId = ""
                root.visualTerrainProfileStatus = "FAILED: VISUAL_PROFILE_INCOMPLETE"
                return
            }
            var snapshotId = String(samples[0].snapshotId || "")
            if (!snapshotId || !snapshotId.startsWith("MAPTILER-VISUAL-SHA256:")) {
                root.visualTerrainProfileSamples = []
                root.visualTerrainProfileSnapshotId = ""
                root.visualTerrainProfileStatus = "FAILED: VISUAL_SNAPSHOT_ID_MISSING"
                return
            }
            for (var i = 0; i < samples.length; ++i) {
                if (!Number.isFinite(Number(samples[i].elevationM)) || !Number.isFinite(Number(samples[i].progress))
                        || String(samples[i].snapshotId || "") !== snapshotId
                        || String(samples[i].evidenceClass || "") !== "VISUAL_ONLY") {
                    root.visualTerrainProfileSamples = []
                    root.visualTerrainProfileSnapshotId = ""
                    root.visualTerrainProfileStatus = "FAILED: VISUAL_SNAPSHOT_MISMATCH"
                    return
                }
            }
            root.visualTerrainProfileSamples = samples
            root.visualTerrainProfileSnapshotId = snapshotId
            root.visualTerrainProfileStatus = "READY_VISUAL_ONLY"
            if (root.simulationPreview) {
                var version = String(routeVersion), status = String(samples[0].terrainFollowingStatus || "")
                Qt.callLater(function() { root.tryLateralAlternative(version,status) })
            }
        }
        function onMissionVisualProfileFailed(missionId, routeId, routeVersion, reason) {
            var pending = root.pendingLateralAlternative
            if (pending && String(missionId) === String(pending.route.missionId)
                    && String(routeId) === String(pending.route.routeId)
                    && String(routeVersion) === String(pending.route.routeVersion)) {
                root.pendingLateralAlternative = null
                root.lateralStatus = "ОБХОД НЕ НАЙДЕН"
                return
            }
            if (String(missionId) !== root.visualTerrainProfileMissionId
                    || String(routeId) !== root.visualTerrainProfileRouteId
                    || String(routeVersion) !== root.visualTerrainProfileRouteVersion)
                return
            root.visualTerrainProfileSamples = []
            root.visualTerrainProfileSnapshotId = ""
            root.visualTerrainProfileStatus = "FAILED: " + String(reason)
        }
    }

    Connections {
        target: root.routeController
        enabled: target !== null
        function onRouteChanged() {
            var current = root.simulationPreview || (root.routeController && root.routeController.routeSnapshot
                    ? root.routeController.routeSnapshot() : null)
            var sameRevision = current
                    && String(current.routeId || "") === root.visualTerrainProfileRouteId
                    && String(current.routeVersion || "") === root.visualTerrainProfileRouteVersion
                    && String(current.calculationInputVersion || "") === root.visualTerrainProfileInputVersion
            if (sameRevision)
                return
            if (root.terrainDataService && root.visualTerrainProfileMissionId)
                root.terrainDataService.cancelMission(root.visualTerrainProfileMissionId)
            root.visualTerrainProfileSamples = []
            root.visualTerrainProfileSnapshotId = ""
            root.requestVisualTerrainProfile()
        }
    }
    readonly property var validatedTerrainProfileSamples: {
        var result = []
        if (!root.hasCanonicalRoute || !root.routeController
                || typeof root.routeController.routeSnapshot !== "function")
            return result
        var snapshot = root.routeController.routeSnapshot()
        var expectedSnapshotId = snapshot && snapshot.environmentSnapshotRefs
                ? String(snapshot.environmentSnapshotRefs.terrainSnapshotId || "") : ""
        if (!expectedSnapshotId
                || root.terrainProfileSnapshotId !== expectedSnapshotId
                || !root.terrainProfileVerticalDatum
                || root.terrainProfileVerticalDatum === "UNKNOWN"
                || !Array.isArray(root.terrainProfileSamples))
            return result
        for (var i = 0; i < root.terrainProfileSamples.length; ++i) {
            var sample = root.terrainProfileSamples[i]
            var progress = Number(sample.progress)
            var elevation = Number(sample.elevationM)
            if (!sample || String(sample.snapshotId || "") !== expectedSnapshotId
                    || !Number.isFinite(progress) || progress < 0 || progress > 1
                    || !Number.isFinite(elevation))
                return []
            result.push({ progress: progress, elevationM: elevation })
        }
        if (result.length < 2)
            return []
        result.sort(function(a, b) { return a.progress - b.progress })
        for (var j = 1; j < result.length; ++j)
            if (result[j].progress <= result[j - 1].progress)
                return []
        return result
    }
    readonly property bool hasCanonicalRoute: routeController !== null && routeController !== undefined
                                             && routeController.waypoints !== undefined
                                             && routeController.waypoints.length >= 2
    readonly property string routeValidationState: hasCanonicalRoute ? routeController.validationState : "EMPTY"
    property var uavModel: []
    // Type-level reference data enriches mission context; it is never substituted for an approved aircraft profile.
    readonly property var selectedUavReferenceType: {
        var selected = root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
                ? root.uavModel[root.selectedUavIndex] : null
        return selected && selected.referenceTypeId ? UavCatalog.typeById(selected.referenceTypeId) : null
    }
    readonly property var selectedUavReferenceModels: selectedUavReferenceType
        ? UavCatalog.modelsForType(selectedUavReferenceType.id) : []
    // Resolve a specific reference model only from an explicit fleet binding.
    readonly property var selectedUavReferenceModel: {
        var selected = root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
                ? root.uavModel[root.selectedUavIndex] : null
        return selected && selected.referenceModelId
                ? UavCatalog.modelById(String(selected.referenceModelId)) : null
    }
    readonly property string selectedUavReferenceBindingStatus: {
        var selected = root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
                ? root.uavModel[root.selectedUavIndex] : null
        if (!selected) return "NO_AIRCRAFT_SELECTED"
        if (selected.recordOrigin === "DEMO_FIXTURE") return "DEMO_FIXTURE_NOT_PHYSICAL_AIRCRAFT"
        if (!selected.referenceModelId) return "MODEL_NOT_ASSIGNED"
        if (!root.selectedUavReferenceModel) return "MODEL_REFERENCE_NOT_FOUND"
        if (selected.referenceTypeId && root.selectedUavReferenceModel.typeId !== selected.referenceTypeId)
            return "MODEL_TYPE_MISMATCH"
        return selected.configurationId ? "CONFIGURATION_ID_LINKED_NOT_APPROVED" : "CONFIGURATION_NOT_LINKED"
    }
    // Assignment result supplied by mission planning; the HMI does not infer task allocation.
    property var missionAssignments: []
    property int selectedUavIndex: -1
    onUavModelChanged: {
        root.maybeRequestWeatherAutomatically()
        root.maybeEvaluateWeatherAutomatically()
    }
    signal uavSelectionRequested(int index)
    // Operational route data belongs to RouteController, not per-window caches.
    property string loadedUavId: ""
    property string missionSummary: ""
    property string missionReviewState: ""
    property var missionTemplateIndices: []
    signal closeRequested()
    signal applyRequested()
    signal mapRequested()

    readonly property color bg: "#07111E"
    readonly property color panel: "#0B1B2B"
    readonly property color line: "#174056"
    readonly property color cyan: "#00DDF2"
    readonly property color textColor: "#DCE8F2"
    readonly property color muted: "#91A8BA"
    readonly property color switchGreen: "#39D353"
    property bool parameterPanelOpen: false
    property int columnLayoutRevision: 0
    property real visibleColumnWeightValue: 1.0
    property real tableSplitRatio: 0.47
    // Live telemetry inputs; connect these to the flight-data source when available.
    property bool liveFlightActive: false
    // Design-time marker keeps the aircraft visible in Qt Design Studio.
    // A connected telemetry feed overrides this preview position.
    // A sample aircraft marker is never enabled implicitly on an operational profile.
    property bool showAircraftPreview: false
    property real previewDistanceKm: 46.7
    property real previewAltitudeM: 180
    property real liveDistanceKm: 0
    property real liveElapsedSeconds: 0
    property real liveAltitudeM: 0
    // Constraints are derived from the canonical controller route, never cached in this window.
    // Editable presentation projection; canonical route data remains in RouteController.
    property var mandatoryPoints: []
    readonly property real plannedDistanceKm: root.virtualRoutePerformance ? root.virtualRoutePerformance.distanceM/1000 : 0
    readonly property real plannedDurationSeconds: root.virtualRoutePerformance ? root.virtualRoutePerformance.durationS : 0
    property var parameterVisibility: ({
        number: true, type: true, point: true, course: true, distance: true, altitude: true,
        airspeed: true, groundspeed: true, time: true, deltaHeight: true, energy: true, note: true
    })
    property var columns: [
        { label: "#", w: 0.035, key: "number" },
        { label: "WP", w: 0.12, key: "type" },
        { label: "ШИРОТА, ДОЛГОТА", w: 0.17, key: "point" },
        { label: "КУРС\n°", w: 0.065, key: "course" },
        { label: "ДИСТАНЦИЯ\nкм", w: 0.075, key: "distance" },
        { label: "ВЫСОТА\nм", w: 0.075, key: "altitude" },
        { label: "V_ВОЗД\nм/с", w: 0.075, key: "airspeed" },
        { label: "V_ПУТ\nм/с", w: 0.075, key: "groundspeed" },
        { label: "ВРЕМЯ\nмин", w: 0.075, key: "time" },
        { label: "Δh\nм", w: 0.06, key: "deltaHeight" },
        { label: "ОСТ. ЭНЕРГИИ\n%", w: 0.07, key: "energy" },
        { label: "ПРИМЕЧАНИЕ", w: 0.15, key: "note" }
    ]
    property var columnOrder: ["number", "type", "point", "course", "distance", "altitude",
                               "airspeed", "groundspeed", "time", "deltaHeight", "energy", "note"]
    function orderedColumns() {
        var result = []
        for (var i = 0; i < root.columnOrder.length; ++i)
            for (var j = 0; j < root.columns.length; ++j)
                if (root.columns[j].key === root.columnOrder[i]) result.push(root.columns[j])
        return result
    }
    function recalculateColumnLayout() {
        var all = root.orderedColumns()
        var total = 0
        for (var i = 0; i < all.length; ++i) {
            if (root.parameterVisibility[all[i].key] !== false)
                total += all[i].w
        }
        root.visibleColumnWeightValue = Math.max(0.001, total)
        root.columnLayoutRevision += 1
    }

    function columnWidth(column) {
        if (root.parameterVisibility[column.key] === false) return 0
        var revision = root.columnLayoutRevision
        return tablePanel.width * column.w / root.visibleColumnWeightValue
    }

    function columnAtX(x) {
        var all = root.orderedColumns()
        var cursor = 0
        var candidates = []
        for (var i = 0; i < all.length; ++i) {
            if (root.parameterVisibility[all[i].key] === false) continue
            var width = root.columnWidth(all[i])
            candidates.push({ key: all[i].key, center: cursor + width / 2 })
            cursor += width
        }
        if (candidates.length === 0) return ""
        for (var j = 0; j < candidates.length; ++j)
            if (x < candidates[j].center) return candidates[j].key
        return candidates[candidates.length - 1].key
    }
    function moveColumn(fromKey, toKey) {
        if (!fromKey || !toKey || fromKey === toKey) return
        var next = root.columnOrder.slice(0)
        var from = next.indexOf(fromKey), to = next.indexOf(toKey)
        if (from < 0 || to < 0) return
        next.splice(from, 1)
        next.splice(to, 0, fromKey)
        root.columnOrder = next
        profileSettings.columnOrderJson = JSON.stringify(next)
    }
    property var tableRows: []
    // Persist the user's selected altitude cell until another altitude cell is chosen.
    property int selectedAltitudeRowIndex: -1

    // The profile's horizontal progress is the shared ordering source for
    // both marker labels and table rows. routeIndex may be stale after dragging.
    function mandatoryRoutePosition(point) {
        return Number(point.progress)
    }

    onTerrainFollowingProfileChanged: Qt.callLater(root.rebuildTableRows)
    function previewFollowingElevation(progress) {
        var samples = root.visualTerrainProfileSamples
        if (!root.terrainFollowingProfile || root.terrainFollowingProfile.status !== "CANDIDATE" || samples.length < 2)
            return NaN
        var lo = 0, hi = samples.length - 1
        while (hi-lo > 1) {
            var mid = Math.floor((lo+hi)/2)
            if (Number(samples[mid].progress) <= progress) lo = mid
            else hi = mid
        }
        var a = samples[lo], b = samples[hi], span = Number(b.progress)-Number(a.progress)
        if (!(span > 0) || progress < Number(a.progress)-1e-9 || progress > Number(b.progress)+1e-9) return NaN
        var t = Math.max(0, Math.min(1, (progress-Number(a.progress))/span))
        return Number(a.followingElevationM) + t*(Number(b.followingElevationM)-Number(a.followingElevationM))
    }
    function rebuildTableRows() {
        var rows = []
        var mandatory = root.mandatoryPoints.slice(0)
        var denominator = Math.max(1, routeModel.count - 1)
        var performance = root.virtualRoutePerformance
        var estimated = performance && performance.rows.length === routeModel.count

        // Route-bound mandatory points retain the identity and sequence slot
        // of their route waypoint. Standalone mandatory points are inserted
        // into the same ordered list below.
        for (var i = 0; i < routeModel.count; i++) {
            var source = routeModel.get(i)
            var progress = root.routeProgressAt(i)
            var bound = null
            for (var m = 0; m < mandatory.length; m++) {
                if (Number(mandatory[m].routeIndex) === i && Number(mandatory[m].routeIndex) >= 0) {
                    bound = mandatory[m]
                    break
                }
            }
            var plan = root.terrainFollowingProfile
            var advisory = root.simulationPreview && plan && plan.status === "CANDIDATE"
            var elevation = advisory ? root.previewFollowingElevation(progress) : NaN
            var previousElevation = advisory && i > 0 ? root.previewFollowingElevation(root.routeProgressAt(i-1)) : NaN
            var estimate = estimated && String(performance.rows[i].waypointId) === String(source.pointName)
                    ? performance.rows[i] : null
            rows.push({
                progress: bound ? Number(bound.progress) : progress,
                order: i,
                pointType: (bound !== null || Boolean(source.mandatory)) ? "Обязательная" : source.pointType,
                pointName: source.pointName,
                coordinates: source.coordinates,
                course: source.course,
                distance: estimate ? (estimate.distanceM/1000).toFixed(3)
                    : bound ? distanceAtProgress(bound.progress).toFixed(3) : source.distance,
                altitude: bound ? String(bound.altitude) : source.altitude,
                airspeed: estimate ? estimate.speedMps.toFixed(1) : source.airspeed,
                groundspeed: estimate ? estimate.speedMps.toFixed(1) : (advisory ? plan.speedMps.toFixed(1) : source.groundspeed),
                time: estimate ? (estimate.elapsedS/60).toFixed(2) : (advisory ? (root.previewDistances[i]/plan.speedMps/60).toFixed(2) : source.time),
                deltaHeight: Number.isFinite(elevation) && Number.isFinite(previousElevation)
                    ? (elevation-previousElevation).toFixed(1) : source.deltaHeight,
                energy: estimate ? estimate.remainingPercent.toFixed(1) : source.energy,
                note: estimate ? (estimate.requiredPercent >= 100 ? "SIL · расчёт / дефицит энергии" : "SIL · расчёт / без ветра")
                    : advisory ? "SIL · без ветра / предварительно" : (bound !== null || Boolean(source.mandatory)) ? "Обязательная точка" : source.note,
                isMandatory: bound !== null || Boolean(source.mandatory),
                mandatoryId: bound ? bound.id : "",
                routeIndex: i
            })
        }

        // Unbound mandatory points become route nodes between the surrounding
        // waypoints and receive the same sequential number as every other node.
        for (var j = 0; j < mandatory.length; j++) {
            var point = mandatory[j]
            if (Number(point.routeIndex) >= 0) continue
            var mp = Math.max(0, Math.min(1, Number(point.progress)))
            var segment = mp * denominator
            var lowerIndex = Math.min(routeModel.count - 1, Math.floor(segment))
            var upperIndex = Math.min(routeModel.count - 1, lowerIndex + 1)
            var fraction = segment - lowerIndex
            var lower = routeModel.get(lowerIndex)
            var upper = routeModel.get(upperIndex)
            var lowerCoords = String(lower.coordinates).split(",")
            var upperCoords = String(upper.coordinates).split(",")
            var latA = Number(lowerCoords[0]), lonA = Number(lowerCoords[1])
            var latB = Number(upperCoords[0]), lonB = Number(upperCoords[1])
            var coords = isFinite(latA) && isFinite(lonA) && isFinite(latB) && isFinite(lonB)
                         ? (latA + (latB-latA)*fraction).toFixed(4) + ", " + (lonA + (lonB-lonA)*fraction).toFixed(4)
                         : "—"
            rows.push({
                progress: mp,
                order: segment + 0.5,
                pointType: "Обязательная",
                pointName: "Обязательная точка",
                coordinates: coords,
                course: "—",
                distance: distanceAtProgress(mp).toFixed(3),
                altitude: Math.round(Number(point.altitude)),
                airspeed: "—",
                groundspeed: "—",
                time: "—",
                deltaHeight: "—",
                energy: "—",
                note: "Требует пересчёта",
                isMandatory: true,
                mandatoryId: point.id,
                routeIndex: -1
            })
        }

        rows.sort(function(a, b) {
            if (a.progress !== b.progress) return a.progress - b.progress
            return a.order - b.order
        })
        root.tableRows = rows
    }

    function distanceAtProgress(progress) {
        if (routeModel.count < 2) return 0
        var p = Math.max(0, Math.min(1, Number(progress)))
        if (root.virtualRoutePerformance && root.virtualRoutePerformance.transit)
            return root.fullProgress(p)*root.plannedDistanceKm
        if (root.previewDistances.length) return p * root.previewDistances[root.previewDistances.length-1] / 1000
        var scaled = p * (routeModel.count - 1)
        var index = Math.min(routeModel.count - 2, Math.floor(scaled))
        var fraction = scaled - index
        var d1 = Number(routeModel.get(index).distance)
        var d2 = Number(routeModel.get(index + 1).distance)
        if (!isFinite(d1)) d1 = 0
        if (!isFinite(d2)) d2 = d1
        return Math.max(0, d1 + (d2 - d1) * fraction)
    }

    // Keep all profile elements visible when route altitude exceeds the preview scale.
    function profileAltitudeScaleMax() {
        var highest = 400
        for (var i = 0; i < routeModel.count; ++i) {
            var routeAltitude = Number(routeModel.get(i).altitude)
            if (isFinite(routeAltitude)) highest = Math.max(highest, routeAltitude)
        }
        for (var j = 0; j < root.mandatoryPoints.length; ++j) {
            var mandatoryAltitude = Number(root.mandatoryPoints[j].altitude)
            if (isFinite(mandatoryAltitude)) highest = Math.max(highest, mandatoryAltitude)
        }
        if (root.liveFlightActive) highest = Math.max(highest, Number(root.liveAltitudeM) || 0)
        else if (root.showAircraftPreview) highest = Math.max(highest, Number(root.previewAltitudeM) || 0)
        return Math.max(400, Math.ceil(highest * 1.10 / 100) * 100)
    }

    function columnValue(rowIndex, key) {
        var row = root.tableRows[rowIndex]
        if (!row) return ""
        var waypointLabel = row.pointName || ("WP" + rowIndex)
        if (waypointLabel.indexOf("WP0") === 0)
            waypointLabel = "WP Start"
        else if (waypointLabel.indexOf("WP") === 0)
            waypointLabel = "WP " + waypointLabel.substring(2).replace(" (Цель)", "")
        else
            waypointLabel = "WP " + waypointLabel
        var values = { number: String(rowIndex + 1), type: waypointLabel,
            point: row.coordinates, course: row.course,
            distance: row.distance, altitude: row.altitude, airspeed: row.airspeed,
            groundspeed: row.groundspeed, time: row.time, deltaHeight: row.deltaHeight,
            energy: row.energy, note: row.note }
        return values[key] === undefined ? "" : values[key]
    }

    function setTableAltitude(rowIndex, value) {
        var row = root.tableRows[rowIndex], altitude = Number(value)
        if (!row || !isFinite(altitude) || altitude < 0 || altitude > 5000) return
        if (row.routeIndex >= 0) {
            root.selectProfilePoint(row.routeIndex)
            if (Math.abs(Number(root.tableRows[rowIndex].altitude)-altitude) > 1e-6)
                root.editProfileAltitude(row.routeIndex, altitude)
        }
    }
    function parameterKey(i) {
        return ["number", "type", "point", "course", "distance", "altitude",
                "airspeed", "groundspeed", "time", "deltaHeight", "energy", "note"][i]
    }
    function toggleParameter(key) {
        var next = Object.assign({}, root.parameterVisibility)
        next[key] = !next[key]
        root.parameterVisibility = next
        root.recalculateColumnLayout()
    }

    Settings {
        id: profileSettings
        category: "BlueSkyPRO/MissionProfile"
        property string columnOrderJson: ""
        property real tableSplitRatio: 0.47

    }

    function assignmentForUav(uavId) {
        for (var i = 0; i < root.missionAssignments.length; ++i)
            if (String(root.missionAssignments[i].uavId) === String(uavId))
                return root.missionAssignments[i]
        return null
    }

    function selectedAircraftId() {
        return root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
               ? String(root.uavModel[root.selectedUavIndex].id) : "DEFAULT"
    }

    function compactMissionFunction() {
        var summary = String(root.missionSummary).toLowerCase()
        if (summary.indexOf("3d") >= 0 && summary.indexOf("карт") >= 0) return "3D-картография"
        if (summary.indexOf("карт") >= 0 || summary.indexOf("съём") >= 0 || summary.indexOf("съем") >= 0) return "Картография"
        if (summary.indexOf("инспек") >= 0) return "Инспекция"
        if (summary.indexOf("монитор") >= 0) return "Мониторинг"
        if (summary.indexOf("лидар") >= 0 || summary.indexOf("lidar") >= 0) return "Лидар"
        return root.missionSummary
    }

    // Compatibility projection for current drawing delegates. Operational edits
    // are forwarded to RouteController; this ListModel is never authoritative.
    // Use the same great-circle distance axis as TerrainRgbRouteSampler.
    // Index spacing would stretch short turn segments and compress long swaths.
    property var previewDistances: []
    property real profileZoom: 1
    property real profileViewStart: 0
    // Selection and editing keep normalized work-route progress. Only drawing
    // and the distance axis include the non-editable transit sections.
    function fullProgress(progress) {
        var p = root.virtualRoutePerformance
        return p && p.transit ? (p.transit.departure.distanceM + Number(progress)*p.coverageDistanceM)/p.distanceM
                             : Number(progress)
    }
    function fullFraction(progress) { return (Number(progress) - root.profileViewStart) * root.profileZoom }
    function profileFraction(progress) { return fullFraction(fullProgress(progress)) }
    function setProfileView(zoom, start) {
        root.profileZoom = Math.max(1, Math.min(32, zoom))
        root.profileViewStart = Math.max(0, Math.min(1 - 1 / root.profileZoom, start))
        profileCanvas.requestPaint()
    }
    function changeProfileZoom(factor, fraction) {
        var old = root.profileZoom, next = Math.max(1, Math.min(32, old * factor))
        var anchor = root.profileViewStart + fraction / old
        root.setProfileView(next, anchor - fraction / next)
    }
    function panProfile(direction) {
        root.setProfileView(root.profileZoom, root.profileViewStart + direction * 0.6 / root.profileZoom)
    }
    function previewAxis(points) {
        var axis = [0], rad = Math.PI / 180
        for (var i = 1; i < points.length; ++i) {
            var a = points[i-1], b = points[i]
            var x = Math.sin((b.latitudeDeg-a.latitudeDeg)*rad/2)
            var y = Math.sin((b.longitudeDeg-a.longitudeDeg)*rad/2)
            var h = x*x + Math.cos(a.latitudeDeg*rad)*Math.cos(b.latitudeDeg*rad)*y*y
            axis.push(axis[i-1] + 12742017.6*Math.asin(Math.sqrt(Math.min(1,Math.max(0,h)))))
        }
        return axis
    }
    function routeProgressAt(i) {
        var d = root.previewDistances
        return d.length > i && d[d.length-1] > 0 ? d[i]/d[d.length-1]
            : i / Math.max(1,routeModel.count-1)
    }
    function syncFromCanonicalRoute() {
        routeModel.clear()
        root.previewDistances = []
        if (!root.hasCanonicalRoute && !root.simulationPreview) {
            root.mandatoryPoints = []
            root.tableRows = []
            profileCanvas.requestPaint()
            return
        }
        var points = root.simulationPreview ? root.simulationPreview.waypoints : root.routeController.waypoints
        root.previewDistances = root.previewAxis(points)
        for (var i = 0; i < points.length; ++i) {
            var p = points[i]
            var pointType = i === 0 ? "Старт" : (i === points.length - 1 ? "Финиш" : "Участок")
            routeModel.append({
                pointType: p.mandatory ? "Обязательная" : pointType,
                pointName: String(p.waypointId),
                mandatory: Boolean(p.mandatory),
                coordinates: Number(p.latitudeDeg).toFixed(6) + ", " + Number(p.longitudeDeg).toFixed(6),
                course: i > 0 && Number.isFinite(SilEditor.bearing(points[i-1], p)) ? SilEditor.bearing(points[i-1], p).toFixed(1) : "—",
                distance: (root.previewDistances[i] / 1000).toFixed(3), altitude: String(p.altitudeM),
                airspeed: "—", groundspeed: "—", time: "—", deltaHeight: "—",
                energy: "—", note: p.mandatory ? "Обязательная точка" : "Не рассчитано"
            })
        }
        var canonicalMandatoryPoints = []
        for (var j = 0; j < points.length; ++j) {
            if (!points[j].mandatory) continue
            canonicalMandatoryPoints.push({
                id: String(points[j].waypointId),
                routeIndex: j,
                progress: root.routeProgressAt(j),
                altitude: Number(points[j].altitudeM)
            })
        }
        root.mandatoryPoints = canonicalMandatoryPoints
        root.rebuildTableRows()
        root.syncWaypointSelection()
    }

    function saveCurrentAircraftData() {
        // Route and operational constraints are owned by RouteController.
    }

    function loadAircraftData(index) {
        root.loadedUavId = index >= 0 && index < root.uavModel.length
                           ? String(root.uavModel[index].id) : "DEFAULT"
        root.syncFromCanonicalRoute()
    }

    function selectAircraft(index) {
        if (index < 0 || index >= root.uavModel.length || index === root.selectedUavIndex) return
        root.saveCurrentAircraftData()
        root.uavSelectionRequested(index)
    }

    onSelectedUavIndexChanged: {
        root.loadAircraftData(root.selectedUavIndex)
        root.maybeRequestWeatherAutomatically()
        root.maybeEvaluateWeatherAutomatically()
    }

    Component.onCompleted: {
        root.recalculateColumnLayout()
        root.tableSplitRatio = Math.max(0, Math.min(1, profileSettings.tableSplitRatio))
        root.syncFromCanonicalRoute()
        root.requestVisualTerrainProfile()
        if (profileSettings.columnOrderJson.length > 0) {
            try {
                var saved = JSON.parse(profileSettings.columnOrderJson)
                if (Array.isArray(saved) && saved.length === root.columns.length)
                    root.columnOrder = saved
            } catch (e) { }
        }
    }

    Connections {
        target: root.routeController
        ignoreUnknownSignals: true
        function onRouteChanged() { root.syncFromCanonicalRoute() }
        function onValidationChanged() { root.syncFromCanonicalRoute() }
    }

    onTableSplitRatioChanged: profileSettings.tableSplitRatio = tableSplitRatio
    anchors.fill: parent
    z: 80
    visible: root.visible

    Rectangle {
        anchors.fill: parent
        color: "#B8000710"
    }

    Rectangle {
        id: dialog
        width: Math.min(1540, parent.width - 18)
        height: Math.min(900, parent.height - 16)
        anchors.centerIn: parent
        color: root.bg
        border.color: root.cyan
        border.width: 1
        radius: 5

        Column {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 7

            Text {
                visible: !root.hasCanonicalRoute
                LayoutMirroring.enabled: false
                width: parent.width
                height: 28
                color: root.terrainFollowingProfile && root.terrainFollowingProfile.status !== "CANDIDATE" ? "#FF625A"
                       : root.terrainFollowingProfile ? "#FFD339" : root.muted
                font.pixelSize: 12
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: root.simulationPreview
                      ? "V-FLT · " + root.terrainFollowingStatusText()
                        + (root.routeEditStatus ? " · " + root.routeEditStatus : root.simulationPreview.manualDraft ? " · РУЧНАЯ ГЕОМЕТРИЯ НЕ ПРОВЕРЕНА" : "") + " · НЕ ДОПУСК"
                      : "ПРОФИЛЬ НЕ РАССЧИТАН · ОЖИДАЕТСЯ КАНОНИЧЕСКИЙ МАРШРУТ"
            }

            Rectangle {
                id: titleBar
                width: parent.width
                height: 34
                color: root.panel
                Text {
                    id: missionTitleText
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    y: (parent.height - height) / 2
                    text: "МИССИЯ"
                    // The profile must not imply a calculated route when the controller is empty.
                    color: root.cyan
                    font.family: "Roboto"
                    font.pixelSize: 15
                    font.bold: false
                }
                Text {
                    id: missionIdText
                    anchors.left: missionTitleText.right
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.missionId
                    color: root.cyan
                    font.family: "Roboto"
                    font.pixelSize: 12
                }
                Text {
                    id: routeStatusText
                    anchors.left: missionIdText.right
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 142
                    text: root.simulationPreview ? "V-FLT · ПРЕДПРОСМОТР"
                            : root.routeValidationState === "VALIDATED" ? "МАРШРУТ ПРОВЕРЕН"
                          : root.routeValidationState === "RECALCULATION_REQUIRED" ? "ТРЕБУЕТСЯ ПЕРЕСЧЁТ"
                          : root.routeValidationState === "BLOCKED" ? "МАРШРУТ ЗАБЛОКИРОВАН"
                          : root.routeValidationState === "CANDIDATE_UNVALIDATED" ? "КАНДИДАТ · НЕ ПРОВЕРЕН"
                          : "МАРШРУТ НЕ ГОТОВ"
                    color: root.routeValidationState === "VALIDATED" ? root.switchGreen
                           : root.routeValidationState === "BLOCKED" ? "#FF625A" : "#FFD339"
                    font.family: "Roboto"
                    font.pixelSize: 10
                    font.bold: false
                    horizontalAlignment: Text.AlignLeft
                    elide: Text.ElideRight
                }
                Row {
                    id: uavTabs
                    anchors.left: routeStatusText.right
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, Math.max(0, collapsedToolsToggle.x - x - 12))
                    height: 34
                    spacing: 6
                    clip: true

                    Repeater {
                        model: root.uavModel
                        delegate: Rectangle {
                            required property int index
                            required property var modelData
                            width: Math.max(120, Math.min(250, tabLabel.implicitWidth + 16))
                            height: uavTabs.height
                            radius: 3
                            color: index === root.selectedUavIndex ? "#102B3A" : "#091725"
                            border.color: index === root.selectedUavIndex ? root.cyan : root.line
                            border.width: 1

                            Text {
                                id: tabLabel
                                anchors.fill: parent
                                anchors.leftMargin: 5
                                anchors.rightMargin: 5
                                property var assignment: root.assignmentForUav(modelData.id)
                                text: (index + 1) + " · " + (assignment ? assignment.task : "Задача не назначена")
                                      + "\n" + (assignment ? assignment.sector : "Сектор не назначен")
                                      + " · " + modelData.id
                                color: index === root.selectedUavIndex ? root.cyan : root.textColor
                                font.family: "Roboto"
                                font.pixelSize: 10
                                font.bold: index === root.selectedUavIndex
                                fontSizeMode: Text.Fit
                                minimumPixelSize: 7
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.selectAircraft(index)
                            }
                        }
                    }
                }

                // When the parameter panel is collapsed, keep its tools button
                // visible in the title bar, immediately left of the close button.
                Text {
                    id: collapsedToolsToggle
                    visible: !root.parameterPanelOpen
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: "☰"
                    color: root.cyan
                    font.pixelSize: 22
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -8
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.parameterPanelOpen = true
                    }
                }
                Rectangle {
                    id: openMapButton
                    anchors.right: parent.right
                    anchors.rightMargin: 150
                    anchors.verticalCenter: parent.verticalCenter
                    width: 96
                    height: 32
                    radius: 3
                    color: "#102B3A"
                    border.color: root.cyan
                    border.width: 1

                    Text {
                        anchors.fill: parent
                        text: "КАРТА"
                        color: root.cyan
                        font.pixelSize: 12
                        font.bold: false
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.mapRequested()
                    }
                }

                Rectangle {
                    id: closeButton
                    anchors.right: parent.right
                    anchors.rightMargin: 58
                    anchors.verticalCenter: parent.verticalCenter
                    width: 84
                    height: 32
                    radius: 3
                    color: "transparent"
                    border.color: root.cyan
                    border.width: 1

                    Text {
                        anchors.fill: parent
                        text: "CLOSE"
                        color: root.cyan
                        font.pixelSize: 13
                        font.bold: false
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.saveCurrentAircraftData()
                            root.closeRequested()
                        }
                    }
                }
            }

            Rectangle {
                id: weatherPanel
                width: parent.width
                height: 68
                color: "#091725"
                border.color: root.line
                radius: 3

                Row {
                    x: 8
                    y: 5
                    height: 27
                    spacing: 6

                    Text {
                        width: 78
                        height: 27
                        text: "GFS / ПОГОДА"
                        color: root.cyan
                        font.family: "Roboto"
                        font.pixelSize: 10
                        font.bold: false
                        verticalAlignment: Text.AlignVCenter
                    }

                    Rectangle {
                        width: 172
                        height: 27
                        color: "#06111D"
                        border.color: "#35536A"
                        TextInput {
                            id: weatherMissionStartInput
                            anchors.fill: parent
                            anchors.margins: 4
                            color: root.textColor
                            font.family: "Roboto"
                            font.pixelSize: 10
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            inputMethodHints: Qt.ImhDate | Qt.ImhTime
                            onTextEdited: root.invalidateWeatherIfInputsChanged()
                            onEditingFinished: root.finishWeatherInputEdit()
                            property string placeholder: "ETD / TAKEOFF UTC"
                            Text {
                                anchors.fill: parent
                                visible: !weatherMissionStartInput.text
                                text: weatherMissionStartInput.placeholder
                                color: "#70879A"
                                font: weatherMissionStartInput.font
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }

                    Rectangle {
                        width: 172
                        height: 27
                        color: "#06111D"
                        border.color: "#35536A"
                        TextInput {
                            id: weatherFromInput
                            anchors.fill: parent
                            anchors.margins: 4
                            color: root.textColor
                            font.family: "Roboto"
                            font.pixelSize: 10
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            readOnly: true
                            text: {
                                var window = root.estimateWeatherWindow(weatherMissionStartInput.text)
                                return window.valid ? window.from : ""
                            }
                            property string placeholder: "AUTO FROM UTC"
                            Text {
                                anchors.fill: parent
                                visible: !weatherFromInput.text
                                text: weatherFromInput.placeholder
                                color: "#70879A"
                                font: weatherFromInput.font
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }

                    Rectangle {
                        width: 172
                        height: 27
                        color: "#06111D"
                        border.color: "#35536A"
                        TextInput {
                            id: weatherToInput
                            anchors.fill: parent
                            anchors.margins: 4
                            color: root.textColor
                            font.family: "Roboto"
                            font.pixelSize: 10
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            readOnly: true
                            text: {
                                var window = root.estimateWeatherWindow(weatherMissionStartInput.text)
                                return window.valid ? window.to : ""
                            }
                            property string placeholder: "AUTO TO ROUTE ETA"
                            Text {
                                anchors.fill: parent
                                visible: !weatherToInput.text
                                text: weatherToInput.placeholder
                                color: "#70879A"
                                font: weatherToInput.font
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }

                    Rectangle {
                        width: 76
                        height: 27
                        color: "#06111D"
                        border.color: "#35536A"
                        TextInput {
                            id: weatherBufferInput
                            anchors.fill: parent
                            anchors.margins: 4
                            color: root.textColor
                            font.family: "Roboto"
                            font.pixelSize: 10
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            inputMethodHints: Qt.ImhDigitsOnly
                            onTextEdited: root.invalidateWeatherIfInputsChanged()
                            onEditingFinished: root.finishWeatherInputEdit()
                            property string placeholder: "BUFFER m"
                            Text {
                                anchors.fill: parent
                                visible: !weatherBufferInput.text
                                text: weatherBufferInput.placeholder
                                color: "#70879A"
                                font: weatherBufferInput.font
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }

                    Rectangle {
                        width: 112
                        height: 27
                        radius: 3
                        color: "#102B3A"
                        border.color: root.cyan
                        Text {
                            anchors.fill: parent
                            text: "ЗАГРУЗИТЬ GFS"
                            color: root.cyan
                            font.family: "Roboto"
                            font.pixelSize: 10
                            font.bold: false
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.hasCanonicalRoute
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                            onClicked: root.requestMissionWeather(
                                weatherFromInput.text, weatherToInput.text,
                                Number(weatherBufferInput.text),
                                root.requiredWeatherAltitudesAglM(),
                                weatherMissionStartInput.text)
                        }
                    }

                    Rectangle {
                        width: 112
                        height: 27
                        radius: 3
                        color: root.weatherCalculationService
                               && root.weatherCalculationService.decoderAvailable ? "#123B2C" : "#202B35"
                        border.color: root.weatherCalculationService
                                      && root.weatherCalculationService.decoderAvailable ? "#45C98B" : "#52616D"
                        opacity: root.weatherAcquisitionStatus === "DOWNLOADS_READY_UNDECODED" ? 1.0 : 0.55
                        Text {
                            anchors.fill: parent
                            text: root.weatherCalculationService
                                  && root.weatherCalculationService.decoderAvailable
                                  ? "ОЦЕНИТЬ МАРШРУТ" : "НЕТ ДЕКОДЕРА"
                            color: root.weatherCalculationService
                                   && root.weatherCalculationService.decoderAvailable ? "#75E6B0" : "#AAB6C0"
                            font.family: "Roboto"
                            font.pixelSize: 9
                            font.bold: false
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: root.weatherAcquisitionStatus === "DOWNLOADS_READY_UNDECODED"
                                     && root.weatherCalculationService
                                     && root.weatherCalculationService.decoderAvailable
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                            onClicked: root.evaluateWeatherRoute()
                        }
                    }
                }

                Row {
                    x: 8
                    y: 36
                    width: parent.width - 16
                    height: 27
                    spacing: 6

                    Text {
                        width: 78
                        height: 27
                        text: "NOTAM / ОКНО"
                        color: root.cyan
                        font.family: "Roboto"
                        font.pixelSize: 10
                        font.bold: false
                        verticalAlignment: Text.AlignVCenter
                    }

                    Rectangle {
                        width: 172
                        height: 27
                        color: "#06111D"
                        border.color: "#35536A"
                        TextInput {
                            id: notamMissionEndInput
                            onTextEdited: root.invalidateNotamRanking()
                            onEditingFinished: root.maybeEvaluateWeatherAutomatically()
                            anchors.fill: parent
                            anchors.margins: 4
                            color: root.textColor
                            font.family: "Roboto"
                            font.pixelSize: 10
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            inputMethodHints: Qt.ImhDate | Qt.ImhTime
                            property string placeholder: "PLANNED END UTC"
                            Text {
                                anchors.fill: parent
                                visible: !notamMissionEndInput.text
                                text: notamMissionEndInput.placeholder
                                color: "#70879A"
                                font: notamMissionEndInput.font
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }

                    Rectangle {
                        width: 76
                        height: 27
                        color: "#06111D"
                        border.color: "#35536A"
                        TextInput {
                            id: notamSafetyBufferInput
                            onTextEdited: root.invalidateNotamRanking()
                            onEditingFinished: root.maybeEvaluateWeatherAutomatically()
                            anchors.fill: parent
                            anchors.margins: 4
                            color: root.textColor
                            font.family: "Roboto"
                            font.pixelSize: 10
                            verticalAlignment: TextInput.AlignVCenter
                            selectByMouse: true
                            inputMethodHints: Qt.ImhDigitsOnly
                            property string placeholder: "BUFFER m"
                            Text {
                                anchors.fill: parent
                                visible: !notamSafetyBufferInput.text
                                text: notamSafetyBufferInput.placeholder
                                color: "#70879A"
                                font: notamSafetyBufferInput.font
                                verticalAlignment: Text.AlignVCenter
                            }
                        }
                    }

                    Text {
                        height: 27
                        width: Math.max(120, parent.width - 350)
                        text: root.weatherAcquisitionMessage.length > 0
                              ? root.weatherAcquisitionMessage
                              : "Защитный буфер NOTAM задаётся отдельно от погодного"
                        color: root.weatherAcquisitionStatus === "BLOCKED"
                               || root.weatherAcquisitionStatus === "WEATHER_ASSESSMENT_INFEASIBLE"
                               ? "#FFD36A" : root.muted
                        font.family: "Roboto"
                        font.pixelSize: 9
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            Row {
                id: contentRow
                width: parent.width
                height: parent.height - titleBar.height - weatherPanel.height - 14
                spacing: 8

                Column {
                    id: mainColumn
                    width: root.parameterPanelOpen
                           ? parent.width - parameterPanel.width - parent.spacing
                           : parent.width
                    height: parent.height
                    Behavior on width { NumberAnimation { duration: 160 } }
                    spacing: 0

                    Rectangle {
                        id: tablePanel
                        width: parent.width
                        height: Math.round((mainColumn.height - splitHandle.height) * root.tableSplitRatio)
                        color: root.bg
                        border.color: root.line
                        radius: 3

                        Column {
                            anchors.fill: parent
                            spacing: 0

                            Row {
                                id: tableHeader
                                width: parent.width
                                height: 40
                                spacing: 0
                                Repeater {
                                    model: root.orderedColumns()
                                    delegate: Rectangle {
                                        id: headerCell
                                        width: root.columnWidth(modelData)
                                        height: tableHeader.height
                                        visible: root.parameterVisibility[modelData.key] !== false
                                        color: headerDragArea.pressed ? "#12394A" : "#0B1B2B"
                                        border.color: root.line
                                        Text {
                                            anchors.fill: parent
                                            anchors.margins: 3
                                            text: modelData.label
                                            color: root.textColor
                                            font.family: "Roboto"
                                            font.pixelSize: 10
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            wrapMode: Text.Wrap
                                        }
                                        MouseArea {
                                            id: headerDragArea
                                            anchors.fill: parent
                                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                            drag.target: null
                                            property real pressX: 0
                                            property real pressY: 0
                                            property bool didDrag: false

                                            onPressed: {
                                                pressX = mouse.x
                                                pressY = mouse.y
                                                didDrag = false
                                            }

                                            onPositionChanged: {
                                                if (pressed &&
                                                    (Math.abs(mouse.x - pressX) > Qt.styleHints.startDragDistance ||
                                                     Math.abs(mouse.y - pressY) > Qt.styleHints.startDragDistance)) {
                                                    didDrag = true
                                                }
                                            }

                                            onReleased: {
                                                if (!didDrag) return
                                                var p = headerDragArea.mapToItem(tableHeader, mouse.x, mouse.y)
                                                root.moveColumn(modelData.key, root.columnAtX(p.x))
                                            }
                                        }
                                    }
                                }
                            }

                            ListView {
                                id: routeTable
                                width: parent.width
                                height: parent.height - tableHeader.height
                                clip: true
                                model: root.tableRows
                                delegate: Row {
                                    id: routeRowDelegate
                                    width: routeTable.width
                                    height: Math.max(37, Math.min(48, routeTable.height / 6))
                                    spacing: 0
                                    property int rowIndex: index
                                    Repeater {
                                        model: root.orderedColumns()
                                        delegate: Rectangle {
                                            width: root.columnWidth(modelData)
                                            height: parent.height
                                            visible: root.parameterVisibility[modelData.key] !== false
                                            color: routeTable.currentIndex === routeRowDelegate.rowIndex ? "#102B3A" : (rowIndex % 2 ? "#091725" : "#0C1D2C")
                                            border.color: root.line
                                            Text {
                                                visible: modelData.key !== "altitude"
                                                anchors.fill: parent
                                                anchors.margins: 4
                                                text: root.columnValue(routeRowDelegate.rowIndex, modelData.key)
                                                color: modelData.key === "energy"
                                                       ? (!Number.isFinite(Number(root.columnValue(routeRowDelegate.rowIndex, modelData.key))) ? root.muted
                                                          : Number(root.columnValue(routeRowDelegate.rowIndex, modelData.key)) <= 0 ? "#FF3548"
                                                          : Number(root.columnValue(routeRowDelegate.rowIndex, modelData.key)) > 70 ? "#64FF00" : "#FFD339")
                                                       : (modelData.key === "type" && root.tableRows[routeRowDelegate.rowIndex].isMandatory ? "#155BFF" : root.textColor)
                                                font.family: "Roboto"
                                                font.pixelSize: 10
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                wrapMode: Text.Wrap
                                                elide: Text.ElideRight
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                visible: modelData.key !== "altitude"
                                                onClicked: root.selectProfilePoint(root.tableRows[routeRowDelegate.rowIndex].routeIndex)
                                            }
                                            // Altitude cells are editable and retain a visible selection state.
                                            Rectangle {
                                                visible: modelData.key === "altitude"
                                                anchors.fill: parent
                                                anchors.margins: 5
                                                color: root.selectedAltitudeRowIndex === routeRowDelegate.rowIndex ? "#12465A" : "transparent"
                                                border.color: root.selectedAltitudeRowIndex === routeRowDelegate.rowIndex ? root.cyan : "#31566A"
                                                border.width: 1
                                                radius: 2
                                                TextInput {
                                                    anchors.fill: parent
                                                    anchors.margins: 2
                                                    text: Number(root.columnValue(routeRowDelegate.rowIndex, "altitude")).toFixed(1)
                                                    color: root.selectedAltitudeRowIndex === routeRowDelegate.rowIndex ? "#FFFFFF" : root.textColor
                                                    font.family: "Roboto"
                                                    font.pixelSize: 11
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                    selectByMouse: true
                                                    validator: DoubleValidator { bottom: 0; top: 5000; decimals: 2; notation: DoubleValidator.StandardNotation }
                                                    property bool userEdited: false
                                                    onTextEdited: userEdited = true
                                                    onActiveFocusChanged: {
                                                        if (activeFocus)
                                                            root.selectedAltitudeRowIndex = routeRowDelegate.rowIndex
                                                    }
                                                    onEditingFinished: {
                                                        if (userEdited && acceptableInput) root.setTableAltitude(routeRowDelegate.rowIndex, text)
                                                        userEdited = false
                                                        text = Qt.binding(function() { return Number(root.columnValue(routeRowDelegate.rowIndex, "altitude")).toFixed(1) })
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Draggable splitter with a wide hit target and fully collapsible panes.
                    Item {
                        id: splitHandle
                        width: parent.width
                        height: 2
                        z: 20

                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width
                            height: splitMouse.containsMouse ? 2 : 1
                            color: splitMouse.containsMouse ? root.cyan : root.line
                            opacity: splitMouse.containsMouse ? 1.0 : 0.8
                        }

                        MouseArea {
                            id: splitMouse
                            anchors.fill: parent
                            anchors.margins: -7
                            hoverEnabled: true
                            cursorShape: Qt.SplitVCursor
                            property real lastY: 0

                            onPressed: lastY = mouse.y
                            onPositionChanged: {
                                if (!pressed) return
                                var delta = mouse.y - lastY
                                lastY = mouse.y
                                var available = mainColumn.height - splitHandle.height
                                if (available <= 0) return
                                var nextHeight = tablePanel.height + delta
                                nextHeight = Math.max(0, Math.min(available, nextHeight))
                                root.tableSplitRatio = nextHeight / available
                            }
                            onDoubleClicked: {
                                if (root.tableSplitRatio <= 0.02 || root.tableSplitRatio >= 0.98)
                                    root.tableSplitRatio = 0.47
                                else
                                    root.tableSplitRatio = root.tableSplitRatio < 0.5 ? 0 : 1
                            }
                        }
                    }

                    Rectangle {
                        id: profilePanel
                        width: parent.width
                        height: mainColumn.height - tablePanel.height - splitHandle.height
                        color: root.bg
                        border.color: root.line
                        radius: 3

                        Column {
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 4
                            Row {
                                width: parent.width
                                height: 26
                                Text {
                                    text: "ПРОФИЛЬ ПОЛЁТА"
                                    color: root.cyan
                                    font.family: "Roboto"
                                    font.pixelSize: 15
                                    font.bold: false
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Item { width: 18; height: 1 }
                                Text {
                                    text: root.visualTerrainScreen
                                          ? "━ AGL     ▰ Рельеф     ┄ Исходный профиль     ━ Огибание     ━ Исходный конфликт"
                                          : "━ Маршрут AGL     ▰ " + (root.validatedTerrainProfileSamples.length >= 2 ? "Рельеф AMSL" : "Рельеф · VISUAL ONLY") + " (правая шкала)     ┄ Ограничение высоты     ○ Точки маршрута"
                                    color: root.muted
                                    font.family: "Roboto"
                                    font.pixelSize: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                            Text {
                                width: parent.width
                                visible: true
                                text: root.selectedUavReferenceType
                                      ? "ТИП БПЛА: " + root.selectedUavReferenceType.name
                                        + "  ·  СПРАВОЧНЫХ МОДЕЛЕЙ: " + root.selectedUavReferenceModels.length
                                        + "  ·  REFERENCE ONLY — НЕ ЯВЛЯЕТСЯ УТВЕРЖДЁННЫМ ПРОФИЛЕМ"
                                      : "ТИП БПЛА НЕ НАЗНАЧЕН В СПРАВОЧНИКЕ"
                                color: root.selectedUavReferenceType ? root.muted : "#FFD339"
                                font.family: "Roboto"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: true
                                text: {
                                    var selected = root.selectedUavIndex >= 0 && root.selectedUavIndex < root.uavModel.length
                                            ? root.uavModel[root.selectedUavIndex] : null
                                    var modelLabel = root.selectedUavReferenceModel
                                            ? root.selectedUavReferenceModel.manufacturer + " " + root.selectedUavReferenceModel.model
                                            : "КОНКРЕТНАЯ МОДЕЛЬ НЕ НАЗНАЧЕНА"
                                    var configLabel = selected && selected.configurationId
                                            ? "CONFIG " + selected.configurationId + " · APPROVAL NOT VERIFIED"
                                            : "КОНФИГУРАЦИЯ НЕ ПРИВЯЗАНА"
                                    var demoLabel = selected && selected.recordOrigin === "DEMO_FIXTURE"
                                            ? " · DEMO FIXTURE — НЕ ФИЗИЧЕСКИЙ БОРТ" : ""
                                    return "МОДЕЛЬ: " + modelLabel + "  ·  " + configLabel + demoLabel
                                }
                                color: root.selectedUavReferenceBindingStatus === "CONFIGURATION_ID_LINKED_NOT_APPROVED"
                                       ? root.muted : "#FFD339"
                                font.family: "Roboto"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: true
                                text: (root.validatedTerrainProfileSamples.length >= 2
                                      ? "РЕЛЬЕФ: " + (root.terrainProfileSourceLabel || "DEM")
                                        + " · " + root.terrainProfileVerticalDatum
                                        + " · SNAPSHOT " + root.terrainProfileSnapshotId
                                      : (root.visualTerrainProfileSamples.length >= 2
                                         ? "РЕЛЬЕФ: MAPTILER TERRAIN RGB · VISUAL ONLY · DATUM UNKNOWN · SNAPSHOT "
                                           + root.visualTerrainProfileSnapshotId.slice(-12)
                                         : "РЕЛЬЕФ: " + root.visualTerrainProfileStatus
                                           + ((root.visualTerrainProfileStatus.indexOf("TERRAIN_TILE_AUTHORIZATION_FAILED") >= 0
                                               || root.visualTerrainProfileStatus === "MAPTILER_CREDENTIAL_NOT_CONFIGURED")
                                              ? " · ADMIN / MAPTILER: " + root.terrainCredentialSource : "")))
                                        + (root.simulationPreview ? " · " + root.transitSummary : "")
                                color: root.validatedTerrainProfileSamples.length >= 2 ? "#8FCB78"
                                       : (root.visualTerrainProfileSamples.length >= 2 ? root.muted : "#FFD339")
                                font.family: "Roboto"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }
                            Text {
                                width: parent.width
                                visible: !!root.virtualRoutePerformance
                                text: {
                                    var p = root.virtualRoutePerformance
                                    return p ? (p.transit ? "SIL · ВЗЛЁТ–ПОСАДКА / БЕЗ ВЕТРА · "
                                                           : "SIL · РАСЧЁТ БЕЗ ВЕТРА / ТОЛЬКО МАРШРУТ · ")
                                            + (p.durationS/60).toFixed(1) + " мин · " + p.consumptionWh.toFixed(1)
                                            + " Вт·ч / " + p.requiredPercent.toFixed(1) + "% · "
                                            + (p.requiredPercent >= 100 ? "ДЕФИЦИТ ЭНЕРГИИ / АКБ 0%" : "ОСТАТОК " + p.remainingPercent.toFixed(1) + "%")
                                            + (p.transit ? " · БЕЗ РЕЗЕРВА" : " · БЕЗ РЕЗЕРВА И ПОСАДКИ") : ""
                                }
                                color: root.virtualRoutePerformance && root.virtualRoutePerformance.requiredPercent >= 100 ? "#FF3548" : root.muted
                                font.family: "Roboto"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                            Canvas {
                                id: profileCanvas
                                width: parent.width
                                height: Math.max(0, parent.height - 72 - (root.virtualRoutePerformance ? 16 : 0))
                                onWidthChanged: requestPaint()
                                onHeightChanged: requestPaint()
                                Connections {
                                    target: root
                                    // Redraw route-node labels whenever a mandatory point moves,
                                    // is added, or is removed. The Canvas computes numbering from
                                    // the current progress-sorted route nodes during onPaint.
                                    function onMandatoryPointsChanged() { profileCanvas.requestPaint() }
                                    function onTerrainProfileSamplesChanged() { profileCanvas.requestPaint() }
                                    function onVirtualRoutePerformanceChanged() { profileCanvas.requestPaint() }
                                    function onVisualTerrainProfileSamplesChanged() { profileCanvas.requestPaint() }
                                    function onTerrainProfileSnapshotIdChanged() { profileCanvas.requestPaint() }
                                    function onTerrainProfileVerticalDatumChanged() { profileCanvas.requestPaint() }
                                    function onLiveFlightActiveChanged() { profileCanvas.requestPaint() }
                                    function onLiveDistanceKmChanged() { profileCanvas.requestPaint() }
                                    function onLiveElapsedSecondsChanged() { profileCanvas.requestPaint() }
                                    function onLiveAltitudeMChanged() { profileCanvas.requestPaint() }
                                    function onLocalReplayPositionChanged() { if (root.visible) profileCanvas.requestPaint() }
                                }
                                onPaint: {
                                    var ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    var left = 42, right = width - 12, top = 18, bottom = height - 28
                                    var plotW = right - left, plotH = bottom - top
                                    if (plotW <= 0 || plotH <= 0) return
                                    var altitudeScale = root.profileAltitudeScaleMax()
                                    var xAt = function(p) { return left + plotW * root.profileFraction(p) }
                                    ctx.strokeStyle = "#17384A"
                                    ctx.lineWidth = 1
                                    for (var gy = 0; gy <= 4; gy++) {
                                        var y = top + plotH * gy / 4
                                        ctx.beginPath(); ctx.moveTo(left, y); ctx.lineTo(right, y); ctx.stroke()
                                    }
                                    for (var gx = 0; gx <= 8; gx++) {
                                        var x = left + plotW * gx / 8
                                        ctx.beginPath(); ctx.moveTo(x, top); ctx.lineTo(x, bottom); ctx.stroke()
                                    }
                                    // Terrain uses the right-hand elevation scale. For a virtual AGL
                                    // preview the sampled trajectory is also drawn in that same scale,
                                    // with advisory conflicts only. The AGL editing scale stays separate.
                                    ctx.save(); ctx.beginPath(); ctx.rect(left, top, plotW, plotH); ctx.clip()
                                    var terrain = root.validatedTerrainProfileSamples.length >= 2
                                            ? root.validatedTerrainProfileSamples
                                            : root.visualTerrainProfileSamples
                                    if (terrain.length >= 2) {
                                        var terrainMin = terrain[0].elevationM
                                        var terrainMax = terrainMin
                                        for (var ti = 1; ti < terrain.length; ++ti) {
                                            terrainMin = Math.min(terrainMin, terrain[ti].elevationM)
                                            terrainMax = Math.max(terrainMax, terrain[ti].elevationM)
                                        }
                                        var compareVisual = root.visualTerrainScreen !== null
                                                && root.validatedTerrainProfileSamples.length < 2
                                        var following = compareVisual && root.terrainFollowingProfile
                                                && root.terrainFollowingProfile.status === "CANDIDATE"
                                        if (compareVisual) {
                                            for (var tv = 0; tv < terrain.length; ++tv) {
                                                terrainMin = Math.min(terrainMin, terrain[tv].visualTrajectoryElevationM)
                                                terrainMax = Math.max(terrainMax, terrain[tv].visualTrajectoryElevationM)
                                                if (following) {
                                                    terrainMin = Math.min(terrainMin, terrain[tv].followingElevationM)
                                                    terrainMax = Math.max(terrainMax, terrain[tv].followingElevationM)
                                                }
                                            }
                                        }
                                        var perf = root.virtualRoutePerformance
                                        var legs = compareVisual && perf && perf.transit
                                                ? [perf.transit.departure, perf.transit.recovery] : []
                                        for (var li=0; li<legs.length; ++li) {
                                            var series = legs[li].points
                                            for (var si=0; si<series.length; ++si) {
                                                terrainMin = Math.min(terrainMin,series[si].groundM)
                                                terrainMax = Math.max(terrainMax,series[si].elevationM)
                                            }
                                        }
                                        var terrainSpan = Math.max(1, terrainMax - terrainMin)
                                        var terrainPad = Math.max(5, terrainSpan * 0.10)
                                        terrainMin -= terrainPad
                                        terrainMax += terrainPad
                                        var terrainY = function(value) {
                                            return bottom - ((value - terrainMin) / (terrainMax - terrainMin)) * plotH
                                        }
                                        ctx.beginPath()
                                        ctx.moveTo(xAt(terrain[0].progress), bottom)
                                        for (var t = 0; t < terrain.length; ++t)
                                            ctx.lineTo(xAt(terrain[t].progress),
                                                       terrainY(terrain[t].elevationM))
                                        ctx.lineTo(xAt(terrain[terrain.length - 1].progress), bottom)
                                        ctx.closePath()
                                        ctx.fillStyle = "rgba(72,132,66,0.30)"
                                        ctx.fill()
                                        ctx.beginPath()
                                        for (var tl = 0; tl < terrain.length; ++tl) {
                                            var terrainX = xAt(terrain[tl].progress)
                                            var terrainLineY = terrainY(terrain[tl].elevationM)
                                            if (tl === 0) ctx.moveTo(terrainX, terrainLineY)
                                            else ctx.lineTo(terrainX, terrainLineY)
                                        }
                                        ctx.strokeStyle = "#8FCB78"
                                        ctx.lineWidth = 2
                                        ctx.stroke()
                                        if (compareVisual) {
                                            // Same vertical scale and source as the terrain; unlike the
                                            // editable AGL plot, this shows the sampled geometric conflict.
                                            if (following) ctx.setLineDash([5, 4])
                                            for (var vi = 1; vi < terrain.length; ++vi) {
                                                var a = terrain[vi - 1], b = terrain[vi]
                                                ctx.beginPath()
                                                ctx.moveTo(xAt(a.progress), terrainY(a.visualTrajectoryElevationM))
                                                ctx.lineTo(xAt(b.progress), terrainY(b.visualTrajectoryElevationM))
                                                ctx.strokeStyle = a.visualIntersection || b.visualIntersection
                                                        ? "#FF3548"
                                                        : a.visualBelowMinimum || b.visualBelowMinimum ? "#FFD339" : "#B5E5FF"
                                                ctx.lineWidth = 3
                                                ctx.stroke()
                                            }
                                            ctx.setLineDash([])
                                            if (following) {
                                                ctx.beginPath()
                                                ctx.moveTo(xAt(terrain[0].progress),
                                                           terrainY(terrain[0].followingElevationM))
                                                for (var fi = 1; fi < terrain.length; ++fi) {
                                                    var f0 = terrain[fi - 1], f1 = terrain[fi]
                                                    var dx = xAt(f1.progress)-xAt(f0.progress)
                                                    var ds = f1.distanceM - f0.distanceM
                                                    var x0 = xAt(f0.progress)
                                                    ctx.bezierCurveTo(x0 + dx/3, terrainY(f0.followingElevationM + f0.followingSlope*ds/3),
                                                                      x0 + 2*dx/3, terrainY(f1.followingElevationM - f1.followingSlope*ds/3),
                                                                      x0 + dx, terrainY(f1.followingElevationM))
                                                }
                                                ctx.strokeStyle = "#6CDDD9"
                                                ctx.lineWidth = 1.15
                                                ctx.stroke()
                                            }
                                        }
                                        for (var legIndex=0; legIndex<legs.length; ++legIndex) {
                                            var leg = legs[legIndex]
                                            var offset = legIndex===0 ? 0 : perf.distanceM-leg.distanceM
                                            for (var layer=0; layer<2; ++layer) {
                                                ctx.beginPath()
                                                for (var j=0; j<leg.points.length; ++j) {
                                                    var sample = leg.points[j]
                                                    var sx = left+plotW*root.fullFraction((offset+sample.distanceM)/perf.distanceM)
                                                    var sy = terrainY(layer ? sample.elevationM : sample.groundM)
                                                    if (j===0) ctx.moveTo(sx,sy)
                                                    else ctx.lineTo(sx,sy)
                                                }
                                                ctx.strokeStyle = layer ? "#FFD166" : "#8FCB78"
                                                ctx.lineWidth = 1.5
                                                ctx.stroke()
                                            }
                                        }
                                        ctx.fillStyle = "#8FCB78"
                                        ctx.font = "10px sans-serif"
                                        ctx.textAlign = "right"

                                        ctx.textAlign = "start"
                                    }
                                    // Altitude restriction
                                    ctx.setLineDash([8, 5]); ctx.strokeStyle = "#FF3548"; ctx.lineWidth = 2
                                    ctx.beginPath(); ctx.moveTo(left, top + plotH * 0.12); ctx.lineTo(right, top + plotH * 0.12); ctx.stroke()
                                    ctx.setLineDash([])
                                    // Route profile with mandatory points inserted into the same
                                    // continuous polyline, ordered by route progress.
                                    var alts = []
                                    for (var ai = 0; ai < routeModel.count; ai++)
                                        alts.push(Number(routeModel.get(ai).altitude))
                                    var profileNodes = []
                                    for (var wi = 0; wi < alts.length; wi++) {
                                        var boundMandatory = null
                                        for (var bm = 0; bm < root.mandatoryPoints.length; bm++) {
                                            if (Number(root.mandatoryPoints[bm].routeIndex) === wi
                                                && Number(root.mandatoryPoints[bm].routeIndex) >= 0) {
                                                boundMandatory = root.mandatoryPoints[bm]
                                                break
                                            }
                                        }
                                        profileNodes.push({
                                            progress: boundMandatory ? Number(boundMandatory.progress) : root.routeProgressAt(wi),
                                            altitude: boundMandatory ? Number(boundMandatory.altitude) : alts[wi],
                                            waypoint: wi,
                                            mandatory: boundMandatory !== null,
                                            mandatoryId: boundMandatory ? boundMandatory.id : ""
                                        })
                                    }
                                    for (var mi = 0; mi < root.mandatoryPoints.length; mi++) {
                                        var mp = root.mandatoryPoints[mi]
                                        if (Number(mp.routeIndex) >= 0) continue
                                        profileNodes.push({ progress: Math.max(0, Math.min(1, Number(mp.progress))),
                                                            altitude: Math.max(0, Math.min(5000, Number(mp.altitude))),
                                                            mandatory: true, mandatoryId: mp.id })
                                    }
                                    profileNodes.sort(function(a, b) { return a.progress - b.progress })
                                    for (var pn = 0; pn < profileNodes.length; pn++)
                                        profileNodes[pn].routeNumber = pn + 1
                                    ctx.beginPath()
                                    for (var p = 0; p < profileNodes.length; p++) {
                                        var px = xAt(profileNodes[p].progress)
                                        var py = bottom - (profileNodes[p].altitude / altitudeScale) * plotH
                                        if (p === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py)
                                    }
                                    ctx.strokeStyle = "#6CDDD9"; ctx.lineWidth = 1.15; ctx.stroke()
                                    // Keep numbering in the route table; only label selected,
                                    // mandatory and terminal points on the profile.
                                    for (var rn = 0; rn < profileNodes.length; rn++) {
                                        var routeNode = profileNodes[rn]
                                        var selectedNode = routeNode.waypoint !== undefined
                                                && String(routeModel.get(routeNode.waypoint).pointName) === root.selectedWaypointId
                                        if (!selectedNode && !routeNode.mandatory && rn !== 0 && rn !== profileNodes.length - 1)
                                            continue
                                        var labelX = xAt(routeNode.progress)
                                        if (labelX < left || labelX > right) continue
                                        var labelY = bottom - (routeNode.altitude / altitudeScale) * plotH - 17
                                        ctx.beginPath(); ctx.arc(labelX, labelY, 6, 0, Math.PI * 2)
                                        ctx.fillStyle = routeNode.waypoint !== undefined
                                                && String(routeModel.get(routeNode.waypoint).pointName) === root.selectedWaypointId
                                                ? "#176C79" : routeNode.mandatory ? "#155BFF" : "#071321"
                                        ctx.fill()
                                        ctx.strokeStyle = routeNode.mandatory ? "#8DB7FF" : root.cyan
                                        ctx.lineWidth = 1.15; ctx.stroke()
                                        ctx.fillStyle = "#FFFFFF"; ctx.font = "10px sans-serif"
                                        ctx.textAlign = "center"; ctx.textBaseline = "middle"
                                        ctx.fillText(String(routeNode.routeNumber), labelX, labelY)
                                    }
                                    ctx.textAlign = "start"; ctx.textBaseline = "alphabetic"
                                    var lastMarkerX = -Infinity, lastMarkerY = -Infinity
                                    for (var m = 0; m < alts.length; m++) {
                                        var nodeProgress = root.routeProgressAt(m)
                                        var nodeAltitude = alts[m]
                                        for (var bm2 = 0; bm2 < root.mandatoryPoints.length; bm2++) {
                                            if (Number(root.mandatoryPoints[bm2].routeIndex) === m
                                                && Number(root.mandatoryPoints[bm2].routeIndex) >= 0) {
                                                nodeProgress = Number(root.mandatoryPoints[bm2].progress)
                                                nodeAltitude = Number(root.mandatoryPoints[bm2].altitude)
                                                break
                                            }
                                        }
                                        var mx = xAt(nodeProgress)
                                        if (mx < left || mx > right) continue
                                        var my = bottom - (nodeAltitude / altitudeScale) * plotH
                                        var active = String(routeModel.get(m).pointName) === root.selectedWaypointId
                                        if (!active && m !== 0 && m !== alts.length - 1
                                                && Math.hypot(mx-lastMarkerX,my-lastMarkerY)<7)
                                            continue
                                        ctx.beginPath(); ctx.arc(mx, my, active ? 3 : (m===0 || m===alts.length-1 ? 2.5 : 1.5), 0, Math.PI * 2)
                                        ctx.fillStyle = active ? "#FFFFFF" : "#6CDDD9"; ctx.fill()
                                        lastMarkerX = mx; lastMarkerY = my
                                    }
                                    for (var mi2 = 0; mi2 < root.mandatoryPoints.length; mi2++) {
                                        var mandatory = root.mandatoryPoints[mi2]
                                        var mandatoryX = xAt(Number(mandatory.progress))
                                        if (mandatoryX < left || mandatoryX > right) continue
                                        var mandatoryY = bottom - (Number(mandatory.altitude) / altitudeScale) * plotH
                                        ctx.strokeStyle = "#155BFF"; ctx.lineWidth = 2; ctx.setLineDash([4, 3])
                                        ctx.beginPath(); ctx.moveTo(mandatoryX, mandatoryY + 10); ctx.lineTo(mandatoryX, bottom); ctx.stroke()
                                        ctx.setLineDash([])
                                        // The draggable marker itself is a QML overlay above this Canvas.
                                        // Canvas retains the guide line and label only.
                                        ctx.fillStyle = "#FFFFFF"; ctx.font = "bold 11px sans-serif"
                                        ctx.fillText("ОБЯЗАТЕЛЬНАЯ", Math.min(right - 105, mandatoryX + 13), Math.max(top + 13, mandatoryY - 25))
                                    }
                                    ctx.restore()
                                    if (terrain.length >= 2) {
                                        ctx.fillStyle = "#8FCB78"; ctx.font = "10px sans-serif"; ctx.textAlign = "right"
                                        ctx.fillText(Math.round(terrainMax) + " m", right, top + 10)
                                        ctx.fillText(Math.round(terrainMin) + " m", right, bottom - 3)
                                        ctx.textAlign = "start"
                                    }
                                    ctx.fillStyle = "#DCE8F2"; ctx.font = "11px sans-serif"
                                    ctx.fillText("Маршрут AGL, м", 3, 12)
                                    if (terrain.length >= 2) ctx.fillText(root.validatedTerrainProfileSamples.length >= 2
                                        ? "Рельеф AMSL, м" : "Рельеф · VISUAL ONLY, м", right - 150, 12)
                                    ctx.fillText("Дистанция, км", Math.max(45, width / 2 - 35), height - 4)
                                    ctx.fillText(String(altitudeScale), left - 32, top + 4)
                                    for (var tick = 0; tick <= 8; ++tick) {
                                        var at = root.profileViewStart + tick / (8 * root.profileZoom)
                                        ctx.fillText((root.virtualRoutePerformance && root.virtualRoutePerformance.transit
                                                ? at*root.plannedDistanceKm : root.distanceAtProgress(at)).toFixed(2),
                                            Math.min(right - 25, left + plotW * tick / 8), bottom + 14)
                                    }

                                    // Aircraft marker: live telemetry takes priority. In the
                                    // design preview, show a clearly marked sample position.
                                    if (alts.length >= 2 && (root.liveFlightActive || root.showAircraftPreview || root.localReplayPosition)) {
                                        var replay = root.liveFlightActive ? null : root.localReplayPosition
                                        var markerDistance = replay ? replay.distanceM/1000 : (root.liveFlightActive ? root.liveDistanceKm : root.previewDistanceKm)
                                        var progress = replay ? replay.progress : root.plannedDistanceKm > 0
                                                ? Math.max(0, Math.min(1, markerDistance / root.plannedDistanceKm)) : 0
                                        var seg = progress * (alts.length - 1)
                                        var segIndex = Math.min(alts.length - 2, Math.floor(seg))
                                        var frac = seg - segIndex
                                        var routeAlt = alts[segIndex] + (alts[segIndex + 1] - alts[segIndex]) * frac
                                        var markerAlt = replay ? replay.altitudeM : root.liveFlightActive && root.liveAltitudeM > 0
                                                        ? root.liveAltitudeM
                                                        : (root.liveFlightActive ? routeAlt : root.previewAltitudeM)
                                        var aircraftX = left+plotW*root.fullFraction(progress)
                                        var aircraftY = bottom - (markerAlt / altitudeScale) * plotH

                                        if (aircraftX < left || aircraftX > right) return
                                        // Halo and vertical leader make the aircraft easy to locate.
                                        ctx.strokeStyle = "#FFFFFF"
                                        ctx.lineWidth = 1
                                        ctx.setLineDash([3, 3])
                                        ctx.beginPath()
                                        ctx.moveTo(aircraftX, aircraftY + 13)
                                        ctx.lineTo(aircraftX, bottom)
                                        ctx.stroke()
                                        ctx.setLineDash([])
                                        ctx.beginPath()
                                        ctx.arc(aircraftX, aircraftY, 13, 0, Math.PI * 2)
                                        ctx.fillStyle = "#00DDF2"
                                        ctx.fill()
                                        ctx.strokeStyle = "#FFFFFF"
                                        ctx.lineWidth = 2
                                        ctx.stroke()

                                        ctx.save()
                                        ctx.translate(aircraftX, aircraftY)
                                        ctx.rotate(-Math.PI / 2)
                                        ctx.fillStyle = "#07111E"
                                        ctx.strokeStyle = "#FFFFFF"
                                        ctx.lineWidth = 1.5
                                        ctx.beginPath()
                                        ctx.moveTo(0, -9)
                                        ctx.lineTo(6, 7)
                                        ctx.lineTo(0, 4)
                                        ctx.lineTo(-6, 7)
                                        ctx.closePath()
                                        ctx.fill()
                                        ctx.stroke()
                                        ctx.restore()

                                        ctx.fillStyle = "#FFFFFF"
                                        ctx.font = "bold 11px sans-serif"
                                        var aircraftLabel = replay ? "БПЛА · SIL PREVIEW" : root.liveFlightActive ? "БПЛА" : "БПЛА · ПРИМЕР"
                                        var labelWidth = ctx.measureText(aircraftLabel).width
                                        var labelX = Math.max(left, Math.min(right - labelWidth, aircraftX + 16))
                                        var labelY = Math.max(top + 14, aircraftY - 17)
                                        ctx.fillStyle = "#07111E"
                                        ctx.fillRect(labelX - 3, labelY - 11, labelWidth + 6, 16)
                                        ctx.fillStyle = "#FFFFFF"
                                        ctx.fillText(aircraftLabel, labelX, labelY)

                                        if (root.liveFlightActive) {
                                            var liveTime = Math.max(0, Math.floor(root.liveElapsedSeconds))
                                            var liveLabel = (Math.floor(liveTime / 3600) < 10 ? "0" : "") + Math.floor(liveTime / 3600) + ":" +
                                                            (Math.floor((liveTime % 3600) / 60) < 10 ? "0" : "") + Math.floor((liveTime % 3600) / 60)
                                            ctx.font = "10px sans-serif"
                                            ctx.fillText(liveLabel, Math.min(right - 35, aircraftX + 10), Math.max(top + 28, aircraftY + 25))
                                        }
                                    }
                                }

                                Row {
                                    z: 40
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.topMargin: 20
                                    anchors.rightMargin: 6
                                    spacing: 3
                                    Repeater {
                                        model: ["←", "−", "1:1", "+", "→"]
                                        delegate: Rectangle {
                                            width: 36; height: 30
                                            radius: 3
                                            color: "#0D2635"
                                            border.color: "#31566A"
                                            Text { anchors.centerIn: parent; color: root.cyan; text: modelData; font.pixelSize: 13 }
                                            MouseArea {
                                                anchors.fill: parent
                                                onClicked: {
                                                    if (modelData === "←") root.panProfile(-1)
                                                    else if (modelData === "→") root.panProfile(1)
                                                    else if (modelData === "−") root.changeProfileZoom(0.5, 0.5)
                                                    else if (modelData === "+") root.changeProfileZoom(2, 0.5)
                                                    else root.setProfileView(1, 0)
                                                }
                                            }
                                        }
                                    }
                                }
                                MouseArea {
                                    id: mandatoryPointMouse
                                    // MouseArea is a child of Canvas: use Canvas-local coordinates.
                                    x: 0
                                    y: 0
                                    width: parent.width
                                    height: parent.height
                                    // Keep this MouseArea alive above the Repeater handles.
                                    // Repeater delegates are recreated when mandatoryPoints changes.
                                    z: 30
                                    hoverEnabled: true
                                    preventStealing: true
                                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.CrossCursor
                                    property real plotLeft: 42
                                    property real plotRight: width - 12
                                    property real plotTop: 18
                                    property real plotBottom: height - 28

                                    onWheel: {
                                        if (wheel.x < plotLeft || wheel.x > plotRight || wheel.y < plotTop || wheel.y > plotBottom)
                                            return
                                        root.changeProfileZoom(wheel.angleDelta.y > 0 ? 1.5 : 1/1.5,
                                            (wheel.x-plotLeft) / Math.max(1, plotRight-plotLeft))
                                        wheel.accepted = true
                                    }
                                    function mandatoryPointAt(x, y) {
                                        var altitudeScale = root.profileAltitudeScaleMax()
                                        var best = -1, bestD = 18 * 18
                                        for (var i = 0; i < root.mandatoryPoints.length; i++) {
                                            var px = plotLeft + root.profileFraction(root.mandatoryPoints[i].progress) * (plotRight - plotLeft)
                                            if (px < plotLeft || px > plotRight) continue
                                            var py = plotBottom - Number(root.mandatoryPoints[i].altitude) / altitudeScale * (plotBottom - plotTop)
                                            var dx = x - px, dy = y - py, d = dx * dx + dy * dy
                                            if (d <= bestD) { best = i; bestD = d }
                                        }
                                        return best
                                    }
                                    function routePointAt(x, y) {
                                        var altitudeScale = root.profileAltitudeScaleMax()
                                        // Match the visible route nodes with a forgiving touch/mouse hit area.
                                        var best = -1, bestD = Infinity, secondD = Infinity
                                        for (var i = 0; i < routeModel.count; i++) {
                                            var px = plotLeft + root.profileFraction(root.routeProgressAt(i)) * (plotRight - plotLeft)
                                            if (px < plotLeft || px > plotRight) continue
                                            var py = plotBottom - Number(routeModel.get(i).altitude) / altitudeScale * (plotBottom - plotTop)
                                            var dx = x - px, dy = y - py, d = Math.hypot(dx,dy)
                                            if (d < bestD) { secondD = bestD; best = i; bestD = d }
                                            else if (d < secondD) secondD = d
                                        }
                                        return bestD <= 22 && secondD-bestD > 0.5 ? best : -1
                                    }

                                    function nearestRouteProgress(x, y) {
                                        var altitudeScale = root.profileAltitudeScaleMax()
                                        // Project the pointer onto every visible profile segment.
                                        var bestProgress = -1, bestDistance = 28 * 28
                                        for (var i = 0; i < routeModel.count - 1; i++) {
                                            var x1 = plotLeft + root.profileFraction(root.routeProgressAt(i)) * (plotRight - plotLeft)
                                            var x2 = plotLeft + root.profileFraction(root.routeProgressAt(i+1)) * (plotRight - plotLeft)
                                            var y1 = plotBottom - Number(routeModel.get(i).altitude) / altitudeScale * (plotBottom - plotTop)
                                            var y2 = plotBottom - Number(routeModel.get(i + 1).altitude) / altitudeScale * (plotBottom - plotTop)
                                            var dx = x2 - x1, dy = y2 - y1
                                            var t = Math.max(0, Math.min(1, ((x-x1)*dx + (y-y1)*dy) / Math.max(1, dx*dx + dy*dy)))
                                            var qx = x1 + t*dx, qy = y1 + t*dy
                                            var ex = x-qx, ey = y-qy, d = ex*ex + ey*ey
                                            if (d < bestDistance) {
                                                bestDistance = d
                                                bestProgress = root.routeProgressAt(i) + t * (root.routeProgressAt(i+1) - root.routeProgressAt(i))
                                            }
                                        }
                                        return bestProgress
                                    }
                                    property int dragRouteIndex: -1
                                    property string dragRouteVersion: ""
                                    property real startMouseY: 0
                                    property real dragStartAltitude: 0
                                    property string dragWaypointId: ""
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    function requestMandatory(kind, index, progress) {
                                        if (!root.simulationPreview) return
                                        var op = kind === "insert" ? {kind:"insert",progress:progress}
                                               : {kind:"mandatory", id:String(routeModel.get(index).pointName),value:kind === "mark"}
                                        root.previewEditRequested(String(root.simulationPreview.routeVersion), op)
                                    }
                                    onPressed: {
                                        if (mouse.x < plotLeft || mouse.x > plotRight || mouse.y < plotTop || mouse.y > plotBottom) {
                                            mouse.accepted = false
                                            return
                                        }
                                        var mandatory = mandatoryPointAt(mouse.x, mouse.y)
                                        var hit = mandatory >= 0 ? Number(root.mandatoryPoints[mandatory].routeIndex)
                                                  : routePointAt(mouse.x, mouse.y)
                                        if (hit < 0) return
                                        root.selectProfilePoint(hit)
                                        if (mouse.button === Qt.RightButton) {
                                            if (root.simulationPreview && mandatory >= 0)
                                                requestMandatory("unmark",hit,0)
                                            else if (root.hasCanonicalRoute && !root.simulationPreview && mandatory >= 0)
                                                root.routeController.removeMandatoryWaypoint(String(root.mandatoryPoints[mandatory].id))
                                            return
                                        }
                                        dragRouteIndex = hit
                                        dragRouteVersion = String(root.simulationPreview ? root.simulationPreview.routeVersion
                                                                  : root.routeController ? root.routeController.routeVersion : "")
                                        startMouseY = mouse.y
                                        dragStartAltitude = Number(routeModel.get(hit).altitude)
                                        dragWaypointId = String(routeModel.get(hit).pointName)
                                    }
                                    onReleased: {
                                        var currentVersion = String(root.simulationPreview ? root.simulationPreview.routeVersion
                                                                    : root.routeController ? root.routeController.routeVersion : "")
                                        // Ignore a click or a drag returned to the original capture
                                        // position. Preserve the precise original altitude and revision.
                                        if (dragRouteIndex >= 0 && dragRouteIndex < routeModel.count
                                                && dragRouteVersion === currentVersion
                                                && String(routeModel.get(dragRouteIndex).pointName) === dragWaypointId
                                                && Math.abs(mouse.y-startMouseY) > 6) {
                                            var altitude = dragStartAltitude
                                                + (startMouseY-mouse.y)/Math.max(1,plotBottom-plotTop)*root.profileAltitudeScaleMax()
                                            var nextAltitude = Math.round(Math.max(0,Math.min(5000,altitude)))
                                            if (Number.isFinite(nextAltitude) && Math.abs(nextAltitude-dragStartAltitude) > 1e-6)
                                                root.editProfileAltitude(dragRouteIndex,nextAltitude)
                                        }
                                        dragRouteIndex = -1
                                    }
                                    onCanceled: dragRouteIndex = -1
                                    onDoubleClicked: {
                                        dragRouteIndex = -1
                                        if (!root.simulationPreview || mouse.button !== Qt.LeftButton) return
                                        var hit = routePointAt(mouse.x,mouse.y)
                                        if (hit >= 0) requestMandatory("mark",hit,0)
                                        else {
                                            var progress = nearestRouteProgress(mouse.x,mouse.y)
                                            if (progress > 0) requestMandatory("insert",-1,progress)
                                        }
                                    }
                                }

                                // Visual marker delegates only. All pointer input is handled by
                                // the persistent mandatoryPointMouse above.
                                Repeater {
                                    id: mandatoryPointHandles
                                    model: root.mandatoryPoints
                                    delegate: Item {
                                        id: mandatoryHandle
                                        width: 22
                                        height: 22
                                        // Interactive handle is aligned to the exact Canvas plot geometry.
                                        z: 20
                                        visible: root.profileFraction(modelData.progress) >= 0 && root.profileFraction(modelData.progress) <= 1
                                        x: 42 + root.profileFraction(modelData.progress) * (profileCanvas.width - 54) - width / 2
                                        y: profileCanvas.height - 28
                                           - (Number(modelData.altitude) / root.profileAltitudeScaleMax()) * (profileCanvas.height - 46)
                                           - height / 2

                                        Rectangle {
                                            width: 10
                                            height: 10
                                            anchors.centerIn: parent
                                            radius: width / 2
                                            color: "#155BFF"
                                            border.color: "#B8D4FF"
                                            border.width: 1
                                        }
                                    }
                                }
                            }

                        }
                    }
                }

                Rectangle {
                    id: parameterPanel
                    z: 40
                    width: root.parameterPanelOpen
                           ? Math.min(300, Math.max(220, contentRow.width * 0.18))
                           : 0
                    height: root.parameterPanelOpen
                           ? Math.min(parent.height, 62 + 12 * 32 + 11 * 4)
                           : 0
                    color: root.bg
                    border.color: root.line
                    radius: 3
                    Behavior on width { NumberAnimation { duration: 160 } }

                    Column {
                        anchors.fill: parent
                        anchors.margins: root.parameterPanelOpen ? 8 : 0
                        spacing: 8

                        Item {
                            width: parent.width
                            height: 38

                            Text {
                                visible: root.parameterPanelOpen
                                anchors.left: parent.left
                                anchors.right: panelToggle.left
                                anchors.rightMargin: 4
                                anchors.verticalCenter: parent.verticalCenter
                                text: "ОТОБРАЖЕНИЕ ПАРАМЕТРОВ"
                                color: root.textColor
                                font.family: "Roboto"
                                font.pixelSize: 14
                                font.bold: false
                                wrapMode: Text.Wrap
                                verticalAlignment: Text.AlignVCenter
                            }

                            Text {
                                id: panelToggle
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                width: 28
                                height: 32
                                text: "☰"
                                color: root.parameterPanelOpen ? "#FFFFFF" : root.cyan
                                font.pixelSize: 22
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter

                                MouseArea {
                                    anchors.fill: parent
                                    anchors.margins: -4
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.parameterPanelOpen = !root.parameterPanelOpen
                                }
                            }
                        }

                        Rectangle {
                            visible: root.parameterPanelOpen
                            width: parent.width
                            height: 1
                            color: root.line
                        }

                        ListView {
                            id: parameterListView
                            visible: root.parameterPanelOpen
                            width: parent.width
                            height: Math.max(0, parent.height - 55)
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            spacing: 4
                            model: [
                                 "№", "Тип", "Точка / координаты", "Курс", "Дистанция",
                                 "Высота", "V_возд", "V_пут", "Время",
                                 "Δh (набор/снижение)", "Энергия", "Примечание"
                             ]

                            delegate: Item {
                                id: parameterRow
                                width: parameterListView.width
                                height: 34

                                property string parameterKey: ["number", "type", "point", "course", "distance", "altitude",
                                                               "airspeed", "groundspeed", "time", "deltaHeight", "energy", "note"][index]
                                property bool parameterChecked: root.parameterVisibility[parameterKey] !== false

                                Rectangle {
                                    id: parameterSwitch
                                    x: 0
                                    y: (parameterRow.height - height) / 2
                                    width: 38
                                    height: 21
                                    radius: 11
                                    color: parameterRow.parameterChecked ? root.switchGreen : "#263847"
                                    border.width: 1
                                    border.color: parameterRow.parameterChecked ? root.switchGreen : "#547084"

                                    Rectangle {
                                        width: 15
                                        height: 15
                                        radius: 8
                                        y: (parameterSwitch.height - height) / 2
                                        x: parameterRow.parameterChecked ? parameterSwitch.width - width - 3 : 3
                                        color: parameterRow.parameterChecked ? "#07111E" : "#B7C7D3"
                                    }
                                }

                                Text {
                                    id: parameterLabel
                                    x: 48
                                    y: (parameterRow.height - height) / 2
                                    width: Math.max(0, parameterRow.width - 48)
                                    text: modelData
                                    color: root.textColor
                                    font.family: "Roboto"
                                    font.pixelSize: 16
                                    verticalAlignment: Text.AlignVCenter
                                    horizontalAlignment: Text.AlignLeft
                                    wrapMode: Text.NoWrap
                                    elide: Text.ElideRight
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.toggleParameter(parameterRow.parameterKey)
                                }
                            }

                        }
                    }
                }
            }
        }

    ListModel {
        id: routeModel
    }
}
}
