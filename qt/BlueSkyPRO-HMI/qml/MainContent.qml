import QtQuick
import QtCore
import "UavReferenceCatalog.js" as UavCatalog
import "SilRouteEditor.js" as SilEditor

Item {
    id: root

    Component.onCompleted: {
        console.warn("BLUESKY_MAIN_CONTENT_CREATED")
        root.syncExecutionWorkspaceContext()
    }
    // BlueSky PRO — Qt Design Studio working screen.
    // Visual composition only. Core / Safety remain authoritative.
    property int toolbarHeight: 54
    property int headerHeight: toolbarHeight
    property int leftWidth: leftPanel.implicitWidth
    property int rightWidth: leftWidth
    property bool leftPanelOpen: true
    property bool rightPanelOpen: true
    // Mission workflow states: AUTO, HIDDEN, MANUAL, VALIDATING
    property string missionState: "AUTO"
    readonly property bool missionVisible: missionState === "AUTO"
    // Validation is part of the manual-mission workflow; keep its UI active.
    readonly property bool missionCreationMode:
        missionState === "MANUAL" || missionState === "VALIDATING"
    readonly property var lifecycleReadinessSnapshot:
        typeof planningBridge !== "undefined" && planningBridge !== null
        ? planningBridge.readinessSnapshot : null
    readonly property var lifecycleCurrentRouteSnapshot: {
        if (typeof routeController === "undefined" || routeController === null)
            return null
        // Read NOTIFY-backed properties so routeChanged invalidates this snapshot
        // before comparing the full mission/route lineage.
        var currentRouteId = routeController.routeId
        var currentRouteVersion = routeController.routeVersion
        var currentInputVersion = routeController.calculationInputVersion
        return routeController.routeSnapshot()
    }
    readonly property bool lifecycleReadinessMatchesCurrentRevision:
        root.lifecycleReadinessSnapshot
        && root.lifecycleCurrentRouteSnapshot
        && String(root.lifecycleReadinessSnapshot.missionId || "") === String(root.missionId)
        && String(root.lifecycleReadinessSnapshot.missionId || "")
           === String(root.lifecycleCurrentRouteSnapshot.missionId || "")
        && String(root.lifecycleReadinessSnapshot.missionVersion || "")
           === String(root.lifecycleCurrentRouteSnapshot.missionVersion || "")
        && String(root.lifecycleReadinessSnapshot.routeId || "")
           === String(root.lifecycleCurrentRouteSnapshot.routeId || "")
        && String(root.lifecycleReadinessSnapshot.routeVersion || "")
           === String(root.lifecycleCurrentRouteSnapshot.routeVersion || "")
        && String(root.lifecycleReadinessSnapshot.calculationInputVersion || "")
           === String(root.lifecycleCurrentRouteSnapshot.calculationInputVersion || "")
    readonly property string lifecycleExecutionProvenance:
        root.lifecycleReadinessSnapshot
        ? String(root.lifecycleReadinessSnapshot.vehicleSourceProvenance || "") : ""
    // The VIRTUAL FLT toolbar button selects the virtual mission workspace.
    // The pinned lifecycle mode/provenance must match that workspace before READY
    // or RELEASED can be displayed; switching workspaces never promotes a status.
    property bool virtualExecutionEnabled: false
    readonly property string lifecycleExpectedExecutionMode:
        root.virtualExecutionEnabled ? "VIRTUAL" : "PHYSICAL"
    readonly property bool lifecycleModeProvenanceMatches:
        root.lifecycleReadinessSnapshot
        && String(root.lifecycleReadinessSnapshot.executionMode || "")
           === root.lifecycleExpectedExecutionMode
        && (root.lifecycleExpectedExecutionMode === "VIRTUAL"
            ? root.lifecycleExecutionProvenance === "SIL_FIXTURE"
            : root.lifecycleExecutionProvenance === "PHYSICAL_LIVE")
    readonly property bool missionReady:
        root.lifecycleReadinessMatchesCurrentRevision
        && root.lifecycleModeProvenanceMatches
        && root.lifecycleReadinessSnapshot.ready === true
    readonly property bool missionReleased:
        root.lifecycleReadinessMatchesCurrentRevision
        && root.lifecycleModeProvenanceMatches
        && root.lifecycleReadinessSnapshot.released === true
    readonly property var pilotChecklistActions:
        root.lifecycleReadinessMatchesCurrentRevision
        && root.lifecycleModeProvenanceMatches
        && Array.isArray(root.lifecycleReadinessSnapshot.pilotActions)
        ? root.lifecycleReadinessSnapshot.pilotActions : []
    readonly property string lifecycleReadinessStatus:
        !root.lifecycleReadinessMatchesCurrentRevision ? "BLOCKED"
        : (!root.lifecycleModeProvenanceMatches ? "BLOCKED_EXECUTION_MODE_OR_PROVENANCE_MISMATCH"
        : String(root.lifecycleReadinessSnapshot.status || "BLOCKED"))

    function synchronizeDraftLifecycle(modelJson) {
        if (typeof planningBridge === "undefined" || planningBridge === null
                || !modelJson || String(modelJson).length === 0)
            return false
        return planningBridge.synchronizeDraftMissionLifecycle(String(modelJson))
    }

    // Both draft builders use the same assignment. Never fall back to physical
    // equipment or calibration in the simulator, even for an unsupported task.
    function draftContext(templateIds, manual) {
        var mode = root.lifecycleExpectedExecutionMode
        var ref = UavCatalog.virtualMt01Reference(mode, templateIds)
        var physical = manual && mode === "PHYSICAL"
        var description = root.missionTaskDescription.trim()
        // A selected virtual MT-01 template supplies its standard task when no custom text exists.
        if (!description && mode === "VIRTUAL" && templateIds.length === 1 && templateIds[0] === "MT-01")
            description = "MT-01: картографирование заданной области (AOI)"
        return {
            taskDescription: description,
            objective: description,
            taskType: templateIds.indexOf("MT-01") >= 0 ? "MAPPING"
                      : (!manual && templateIds.length ? templateIds[0] : ""),
            executionMode: mode,
            vehicleAssignments: ref ? [ref.vehicle] : (physical ? root.manualVehicleAssignments : []),
            equipmentAssignments: ref ? [ref.camera] : (physical ? root.manualEquipmentAssignments : [])
        }
    }

    readonly property var virtualMapping: UavCatalog.virtualMt01Reference(
        root.lifecycleExpectedExecutionMode,
        root.missionCreationMode ? root.manualSelectedTemplateIds : root.missionTemplateIds)
    readonly property var activeCameraParameters: root.virtualMapping
        ? root.virtualMapping.cameraParameters
        : (root.lifecycleExpectedExecutionMode === "PHYSICAL" ? root.mt01CameraParameters : ({}))

    function buildAutoDraft() {
        var context = root.draftContext(root.missionTemplateIds, false)
        var version = Math.max(root.autoMissionVersion, root.manualMissionVersion + 1)
        var draft = manualMissionModelAdapter.buildAutoMissionV2(
                    root.missionTemplateIds, root.missionId, version, context)
        root.autoMissionVersion = version + 1
        root.autoMissionModelJson = draft.valid ? String(draft.missionModelJson || "") : ""
        root.autoMissionModelStatus = draft.valid
                ? (draft.geometryComplete ? "DRAFT" : "DRAFT_AOI_AND_CONFIGURATION_REQUIRED")
                : draft.errors.join(", ")
        if (draft.valid && !root.synchronizeDraftLifecycle(root.autoMissionModelJson)) {
            root.autoMissionModelJson = ""
            root.autoMissionModelStatus = "LIFECYCLE_DRAFT_REGISTRATION_FAILED"
        }
    }

    // A workspace switch starts a distinct mission identity. Results, route
    // candidates and readiness from the previous execution mode are invalidated.
    // Manual geometry is retained for editing, but its mission aggregate must be
    // rebuilt under the newly pinned execution mode before planning can continue.
    function syncExecutionWorkspaceContext() {
        var nextMode = root.lifecycleExpectedExecutionMode
        if (root.observedExecutionMode === nextMode)
            return
        var previousMode = root.observedExecutionMode
        root.observedExecutionMode = nextMode
        if (previousMode.length === 0)
            return

        if (typeof planningBridge !== "undefined" && planningBridge !== null) {
            if (planningBridge.running)
                planningBridge.stopProcess()
            planningBridge.clear()
        }
        if (typeof routeController !== "undefined" && routeController !== null)
            routeController.clear()

        root.manualMissionVersion = Math.max(root.manualMissionVersion + 1, root.autoMissionVersion)
        root.manualMt01Result = ({})
        root.manualSetRequested = false
        root.manualSetBlocked = true
        root.manualSetBaselineResultId = ""

        if (root.missionState === "VALIDATING")
            root.missionState = "MANUAL"

        root.manualMissionModelJson = ""
        if (root.missionState === "MANUAL") {
            root.manualModelValidationStatus = "EXECUTION_MODE_CHANGED_REBUILD_REQUIRED"
            // Defer rebuilding the inactive workspace until the operator returns.
            if (root.autoMissionModelJson.length > 0) {
                root.autoMissionModelJson = ""
                root.autoMissionModelStatus = "EXECUTION_MODE_CHANGED_REBUILD_REQUIRED"
            }
        } else if (root.autoMissionModelJson.length > 0) {
            root.buildAutoDraft()
        }
    }

    onMissionIdChanged: root.syncExecutionWorkspaceContext()
    property bool manualCompositionComplete: false
    // Shared map view state: retained while switching mission templates and tools.
    property real mapPanX: 0
    property real mapPanY: 0
    property real mapZoom: 1.0
    readonly property bool manualValidationStarted: missionState === "VALIDATING"
    property bool manualSetRequested: false
    property bool manualSetBlocked: false
    property string manualModelValidationStatus: "NOT_CHECKED"
    property string manualMissionModelJson: ""
    property string missionTaskDescription: ""
    // Task-intake snapshot for traceability; not a canonical trajectory or
    // an authorization and not an input to the existing planning algorithms.
    property var missionTaskModuleAdvice: ({})
    property string autoMissionModelJson: ""
    readonly property string activeMissionModelJson:
        (missionState === "MANUAL" || missionState === "VALIDATING")
        ? manualMissionModelJson : autoMissionModelJson
    property string autoMissionModelStatus: "NOT_BUILT"
    property int autoMissionVersion: 1
    // Physical assignments are owned by the approved configuration selector.
    property var manualVehicleAssignments: []
    property var manualEquipmentAssignments: []
    property var mt01CameraParameters: ({})
    property var manualMt01Result: ({})
    readonly property var silInitialPreview: {
        var p = root.manualMt01Result.simulationPreview
        return root.virtualMapping && root.manualMissionModelJson && p
            && String(p.missionId) === String(root.missionId)
            && String(p.missionVersion) === String(root.manualMissionVersion)
            && root.manualMt01Result.releaseTarget === "SIMULATOR_ONLY"
            && root.manualMt01Result.esorvdSubmissionAllowed === false ? SilEditor.normalizeRoute(p) : null
    }
    property var silAutomaticAlternative: null
    property string silAutomaticSourceVersion: ""
    readonly property var silBasePreview: root.silInitialPreview && root.silAutomaticAlternative
            && String(root.silInitialPreview.routeVersion) === root.silAutomaticSourceVersion
            ? root.silAutomaticAlternative : root.silInitialPreview
    onSilInitialPreviewChanged: {
        if (!root.silInitialPreview || String(root.silInitialPreview.routeVersion) !== root.silAutomaticSourceVersion) {
            root.silAutomaticAlternative = null
            root.silAutomaticSourceVersion = ""
        }
    }

    function acceptSilAlternative(baseVersion, alternative) {
        var current = root.silPreview
        if (!current || current.manualDraft || root.silAutomaticAlternative
                || String(current.routeVersion) !== String(baseVersion)
                || !root.silInitialPreview)
            return
        var options = root.manualMt01Result.simulationLateralAlternatives || []
        for (var i = 0; i < options.length; ++i) {
            if (SilEditor.sameRevision(options[i], alternative)) {
                root.silAutomaticSourceVersion = String(root.silInitialPreview.routeVersion)
                root.silAutomaticAlternative = SilEditor.normalizeRoute(options[i])
                return
            }
        }
    }

    readonly property var silTransitSketch: SilEditor.transitSketch(root.silPreview, root.manualMissionModelJson)

    // The playback is an isolated UI preview, never mission lifecycle state,
    // simulator telemetry, package release, flight authorization or evidence.
    readonly property var virtualCalculatedTiming: root.virtualExecutionEnabled
        && SilEditor.performanceMatchesRoute(root.silPreview,missionProfileWindow.virtualRoutePerformance)
        ? SilEditor.calculatedSchedule(missionProfileWindow.plannedDepartureUtc,
            missionProfileWindow.virtualRoutePerformance.durationS,
            missionProfileWindow.plannedScreeningEndUtc, true) : null
    readonly property var displayedMissionTiming: root.virtualExecutionEnabled
        ? root.virtualHeader : missionProfileWindow.physicalCalculatedTiming
    readonly property bool localPreviewMode: root.virtualExecutionEnabled && !root.missionReleased
    readonly property var localPreviewState: {
        if (!root.localPreviewMode || root.activeTool === "ADMIN")
            return {available:false,reason:""}
        var preview = root.silPreview
        var p = missionProfileWindow.virtualRoutePerformance
        var matchesRoute = preview
            && missionProfileWindow.visualTerrainProfileMissionId === String(preview.missionId)
            && missionProfileWindow.visualTerrainProfileRouteId === String(preview.routeId)
            && missionProfileWindow.visualTerrainProfileRouteVersion === String(preview.routeVersion)
            && missionProfileWindow.visualTerrainProfileInputVersion === String(preview.calculationInputVersion)
        var profileStatus = missionProfileWindow.visualTerrainProfileStatus
        var plan = missionProfileWindow.terrainFollowingProfile
        var followingStatus = plan ? plan.status : ""
        var current = matchesRoute && profileStatus === "READY_VISUAL_ONLY"
            && plan && followingStatus === "CANDIDATE"
        return SilEditor.localPreviewState(preview,p,root.virtualCalculatedTiming,
                                           missionProfileWindow.visualTerrainProfileSnapshotId,!!current,
                                           {matchesRoute:!!matchesRoute, profileStatus:profileStatus,
                                            followingStatus:followingStatus, transitRequired:true,
                                            transitReason:missionProfileWindow.transitSummary})
    }
    property bool localPreviewRunning: false
    property string localPreviewKey: ""
    property string localPreviewStatus: ""
    property real localPreviewElapsedS: 0
    readonly property real localPreviewRate: 10
    readonly property var localReplayPosition: root.localPreviewKey && root.localPreviewState.available
        && root.localPreviewKey === root.localPreviewState.key
        ? SilEditor.localPreviewPosition(root.silPreview,missionProfileWindow.virtualRoutePerformance,
                                         root.localPreviewElapsedS) : null
    readonly property var virtualHeader: root.virtualExecutionEnabled
        ? SilEditor.virtualHeaderPresentation(root.silPreview,missionProfileWindow.virtualRoutePerformance,
            root.virtualCalculatedTiming,missionProfileWindow.plannedDepartureUtc,
            root.localPreviewState,root.localReplayPosition,root.localPreviewRunning,
            root.localPreviewMode,root.missionReady) : null
    readonly property var virtualHeaderMessages: root.virtualExecutionEnabled
        ? SilEditor.virtualReadinessMessages(root.localPreviewState,root.localPreviewMode,
            root.missionReady,root.lifecycleReadinessStatus) : null
    // UI-only projection from the same immutable revision and replay position.
    // Never assign values from this card to the physical fleet or mission model.
    readonly property var virtualUavCard: root.virtualExecutionEnabled
        ? SilEditor.virtualAircraftCard(root.virtualMapping, root.silPreview,
            missionProfileWindow.virtualRoutePerformance, root.virtualCalculatedTiming,
            root.localReplayPosition, root.localPreviewRunning, root.localPreviewState) : null
    function clearLocalPreview() {
        root.localPreviewRunning = false
        root.localPreviewKey = ""
        root.localPreviewStatus = ""
        root.localPreviewElapsedS = 0
    }
    onLocalPreviewStateChanged: {
        if (root.localPreviewKey && (!root.localPreviewState.available || root.localPreviewKey !== root.localPreviewState.key))
            root.clearLocalPreview()
    }
    function startOrStopLocalPreview() {
        if (!root.localPreviewMode) return
        if (root.localPreviewRunning) { root.clearLocalPreview(); return }
        if (!root.localPreviewState.available) return
        root.localPreviewElapsedS = 0
        root.localPreviewKey = root.localPreviewState.key
        root.localPreviewStatus = "ПРОИГРЫВАНИЕ"
        root.localPreviewRunning = true
        root.leftPanelOpen = false
        root.missionProfileOpen = false
    }
    Timer {
        id: localPreviewTimer
        interval: 200
        repeat: true
        running: root.localPreviewRunning
        onTriggered: {
            if (!root.localPreviewState.available || root.localPreviewKey !== root.localPreviewState.key) {
                root.clearLocalPreview()
                return
            }
            var p = missionProfileWindow.virtualRoutePerformance
            root.localPreviewElapsedS = Math.min(p.durationS,
                root.localPreviewElapsedS + localPreviewTimer.interval/1000*root.localPreviewRate)
            if (root.localPreviewElapsedS >= p.durationS) {
                root.localPreviewRunning = false
                root.localPreviewStatus = "ПРОИГРЫВАНИЕ ЗАВЕРШЕНО"
            }
        }
    }
    property var silDraft: null
    property var silDraftBase: null
    property int silEditSequence: 0
    property string selectedRouteWaypointId: ""
    property string silEditStatus: ""
    readonly property var silPreview: SilEditor.sameRevision(root.silDraftBase, root.silBasePreview)
                                              && root.silDraft ? root.silDraft : root.silBasePreview
    readonly property string silElevationKey: SilEditor.elevationRevisionKey(root.silPreview)
    onSilBasePreviewChanged: {
        if (!SilEditor.sameRevision(root.silDraftBase, root.silBasePreview)) {
            root.silDraft = null
            root.silDraftBase = null
            root.selectedRouteWaypointId = ""
            root.silEditStatus = ""
        }
    }

    function editSilRoute(version, operation) {
        var current = root.silPreview
        if (!current || String(current.routeVersion) !== String(version))
            return false
        var result = SilEditor.edit(current, operation, ++root.silEditSequence)
        if (!result) {
            root.silEditStatus = "ИЗМЕНЕНИЕ НЕ ПРИНЯТО"
            return false
        }
        root.silEditStatus = ""
        root.silDraftBase = root.silBasePreview
        root.silDraft = result.route
        root.selectedRouteWaypointId = result.selected
        return true
    }

    function selectRoutePoint(version, waypointId, preview) {
        var current = preview ? root.silPreview
                    : (!root.silPreview && typeof routeController !== "undefined" && routeController
                       ? routeController.routeSnapshot() : null)
        if (current && String(current.routeVersion) === String(version)
                && current.waypoints.some(function(p) { return String(p.waypointId) === String(waypointId) }))
            root.selectedRouteWaypointId = String(waypointId)
    }

    Connections {
        target: typeof routeController !== "undefined" ? routeController : null
        function onPreviewPositionRequested(version, waypointId, latitudeDeg, longitudeDeg) {
            root.editSilRoute(version, {kind:"position", id:waypointId, latitude:latitudeDeg, longitude:longitudeDeg})
        }
        function onWaypointSelectionRequested(version, waypointId, preview) {
            root.selectRoutePoint(version, waypointId, preview)
        }
    }

    property string manualSetBaselineResultId: ""
    // Manual input version advances whenever templates or operator geometry changes.
    property int manualMissionVersion: 1
    property var manualSelectedTemplateIds: []
    property bool warningActive: true
    // Explicit header-triggered map review; independent of the right-panel Map Alerts toggle.
    property bool headerAlertsOpen: false
    readonly property int systemMessageCount: rightPanel.visibleSystemMessages().length
    onSystemMessageCountChanged: {
        if (root.virtualExecutionEnabled && root.systemMessageCount === 0)
            root.headerAlertsOpen = false
    }
    property int selectedUavIndex: -1
    property bool contextOverlayOpen: false
    readonly property var selectedUav: root.virtualExecutionEnabled ? root.virtualUavCard
        : (selectedUavIndex >= 0 && selectedUavIndex < uavStatus.uavModel.length ? uavStatus.uavModel[selectedUavIndex] : null)
    readonly property string selectedUavId: selectedUav ? selectedUav.id : "NO UAV SELECTED"
    property string uavDecision: ""
    property string lastJournalEvent: ""
    property string missionIdBase: "BS-260920-A-001"
    readonly property string missionId:
        root.missionIdBase + (root.lifecycleExpectedExecutionMode === "VIRTUAL" ? "-VF" : "-PH")
    property string observedExecutionMode: ""
    // Mission review status is independent of flight readiness.
    property string missionReviewState: "REWORK"
    // Populated by the mission/task aggregation layer; current value is a design-preview example.
    property string missionSummary: "Картография · 3D-реконструкция · Экомониторинг"
    // Design Studio fixture only. Production assignments must come from the planning allocator.
    property var missionAssignments: [
        { uavId: "BS-001", templateIndex: 1, task: "3D-картография", sector: "Северный склон" },
        { uavId: "BS-002", templateIndex: 1, task: "3D-картография", sector: "Южный склон" },
        { uavId: "BS-003", templateIndex: 1, task: "3D-картография", sector: "Западный склон" },
        { uavId: "BS-004", templateIndex: 7, task: "Экомониторинг", sector: "Периметр" }
    ]
    property bool missionProfileOpen: false
    // Planning-core result injected by the application/planning bridge; QML never calculates it.
    // Bind only the validated result published by PlanningBridge.
    // Empty bridge output remains unavailable; QML never invents route/readiness data.
    // Do not expose a late planning result to a different active mission.
    readonly property var planningResult:
        typeof planningBridge !== "undefined"
        && planningBridge !== null
        && planningBridge.result !== undefined
        && planningBridge.result !== null
        && String(planningBridge.result.missionId) === String(root.missionId)
        ? planningBridge.result : null
    // A green SET requires a fresh result for this mission and an authoritative PASS.
    readonly property bool manualSetSucceeded:
        root.manualSetRequested && root.planningResult
        && String(root.planningResult.resultId || "") !== root.manualSetBaselineResultId
        && root.planningResult.verification
        && root.planningResult.verification.finalGateStatus === "PASS"
        && root.planningResult.verification.releaseStatus === "RELEASE_ELIGIBLE"
        && root.planningResult.verification.verified === true
    // While an operator edit is awaiting recalculation, a late result for the
    // previous route revision must never replace the edited canonical route.
    function planningCandidateMatchesCurrentEdit(candidate) {
        if (!candidate || typeof routeController === "undefined" || routeController === null)
            return false
        if (routeController.validationState !== "RECALCULATION_REQUIRED")
            return true
        var current = routeController.routeSnapshot()
        return String(candidate.routeId || "") === String(current.routeId || "")
                && String(candidate.routeVersion || "") === String(current.routeVersion || "")
                && String(candidate.calculationInputVersion || "")
                   === String(current.calculationInputVersion || "")
    }

    function syncPlanningRouteCandidate() {
        var result = root.planningResult
        var resultPayload = result && result.result ? result.result : null
        var candidates = resultPayload && Array.isArray(resultPayload.routeCandidates)
                ? resultPayload.routeCandidates : []
        if (candidates.length > 0) {
            if (typeof routeController !== "undefined" && routeController !== null) {
                var candidateSetMatchesMission = candidates.every(function(item) {
                    return String(item.missionId || "") === String(root.missionId)
                })
                var selectedId = String(resultPayload.selectedCandidateId || "")
                var selectedCandidate = null
                for (var i = 0; i < candidates.length; ++i) {
                    if (String(candidates[i].candidateId || "") === selectedId) {
                        selectedCandidate = candidates[i]
                        break
                    }
                }
                if (!selectedCandidate && candidates.length > 0)
                    selectedCandidate = candidates[0]
                // Never replace an operator-edited route with a result calculated
                // for an older route/input revision.
                if (candidateSetMatchesMission
                        && root.planningCandidateMatchesCurrentEdit(selectedCandidate))
                    routeController.loadCandidateSet(candidates, selectedId)
                else if (!candidateSetMatchesMission)
                    routeController.clear()
            }
            return
        }

        var candidate = resultPayload ? resultPayload.routeCandidate : null
        if (candidate !== null && candidate !== undefined
                && String(candidate.missionId) === String(root.missionId)) {
            if (typeof routeController !== "undefined" && routeController !== null) {
                if (!root.planningCandidateMatchesCurrentEdit(candidate))
                    return
                var loaded = routeController.loadCandidate(candidate)
                if (loaded) {
                    var verification = result.verification || ({})
                    var accepted = verification.finalGateStatus === "PASS"
                            && verification.releaseStatus === "RELEASE_ELIGIBLE"
                            && verification.verified === true
                    routeController.publishValidation(
                                String(candidate.routeVersion || ""),
                                String(candidate.calculationInputVersion || ""),
                                accepted,
                                accepted ? "PLANNING_RESULT_FINAL_GATE_PASS"
                                         : "PLANNING_RESULT_NOT_RELEASE_ELIGIBLE")
                }
            }
        } else {
            // Never leave a route from the previous mission visible when the
            // active mission changes or the bridge no longer has its candidate.
            if (typeof routeController !== "undefined" && routeController !== null)
                routeController.clear()
        }
    }
    function missionNotamQueryArea(geometryJson, safetyBufferM) {
        var document
        try {
            document = JSON.parse(String(geometryJson || "{}"))
        } catch (error) {
            return { valid: false, reason: "MISSION_GEOMETRY_JSON_INVALID" }
        }
        var objects = Array.isArray(document.geometryObjects) ? document.geometryObjects : []
        var points = []
        objects.forEach(function(item) {
            var kind = String(item.geometryType || "").toUpperCase()
            if (kind.indexOf("POLYGON") < 0 || !Array.isArray(item.coordinates))
                return
            item.coordinates.forEach(function(point) {
                if (!Array.isArray(point) || point.length < 2)
                    return
                var lon = Number(point[0])
                var lat = Number(point[1])
                if (Number.isFinite(lon) && Number.isFinite(lat)
                        && lon >= -180 && lon <= 180 && lat >= -90 && lat <= 90)
                    points.push({ lat: lat, lon: lon })
            })
        })
        if (points.length < 3)
            return { valid: false, reason: "MISSION_AOI_POLYGON_REQUIRED_FOR_NOTAM_QUERY" }

        var latitude = points.reduce(function(sum, point) { return sum + point.lat }, 0) / points.length
        var longitude = points.reduce(function(sum, point) { return sum + point.lon }, 0) / points.length
        var earthRadiusM = 6371008.8
        var maxDistanceM = 0
        points.forEach(function(point) {
            var dLat = (point.lat - latitude) * Math.PI / 180
            var dLon = (point.lon - longitude) * Math.PI / 180
            var a = Math.sin(dLat / 2) * Math.sin(dLat / 2)
                    + Math.cos(latitude * Math.PI / 180) * Math.cos(point.lat * Math.PI / 180)
                    * Math.sin(dLon / 2) * Math.sin(dLon / 2)
            var distanceM = 2 * earthRadiusM * Math.atan2(Math.sqrt(a), Math.sqrt(Math.max(0, 1 - a)))
            maxDistanceM = Math.max(maxDistanceM, distanceM)
        })
        // The acquisition margin does not replace the planner's explicit safety buffer.
        var marginM = Math.max(2 * 1852, Number(safetyBufferM) || 0)
        var radiusNm = Math.max(1, Math.ceil((maxDistanceM + marginM) / 1852))
        if (radiusNm > 100)
            return { valid: false, reason: "MISSION_AOI_EXCEEDS_FAA_NMS_100NM_QUERY_LIMIT" }
        return { valid: true, latitude: latitude, longitude: longitude,
                 radiusNm: radiusNm, requiredRadiusM: maxDistanceM + marginM }
    }

    function missionNotamSnapshotCovers(area) {
        if (!area.valid || typeof faaNmsClient === "undefined" || faaNmsClient === null
                || !faaNmsClient.missionNotamSnapshotId)
            return false
        var snapshotRadius = Number(faaNmsClient.missionNotamQueryRadiusM)
        var snapshotLatitude = Number(faaNmsClient.missionNotamQueryLatitude)
        var snapshotLongitude = Number(faaNmsClient.missionNotamQueryLongitude)
        var epoch = Number(faaNmsClient.missionNotamSnapshotEpochS)
        if (!Number.isFinite(epoch) || epoch <= 0 || epoch * 1000 > Date.now()
                || !Number.isFinite(snapshotRadius) || snapshotRadius <= 0
                || !Number.isFinite(snapshotLatitude) || Math.abs(snapshotLatitude) > 90
                || !Number.isFinite(snapshotLongitude) || Math.abs(snapshotLongitude) > 180)
            return false
        var dLat = (area.latitude - snapshotLatitude) * Math.PI / 180
        var dLon = (area.longitude - snapshotLongitude) * Math.PI / 180
        var a = Math.sin(dLat / 2) * Math.sin(dLat / 2)
                + Math.cos(snapshotLatitude * Math.PI / 180) * Math.cos(area.latitude * Math.PI / 180)
                * Math.sin(dLon / 2) * Math.sin(dLon / 2)
        var distanceM = 2 * 6371008.8 * Math.atan2(Math.sqrt(a), Math.sqrt(Math.max(0, 1 - a)))
        return distanceM + area.requiredRadiusM <= snapshotRadius
    }

    // One request for SET and weather reranking. This cache interval only
    // controls reuse on demand, never the validity of a flight release.
    property int missionNotamCacheSeconds: 15 * 60
    property var pendingMissionNotams: null

    function manualInputKey() {
        return JSON.stringify([root.manualSelectedTemplateIds,
                               root.draftContext(root.manualSelectedTemplateIds, true),
                               root.activeCameraParameters, missionProfileWindow.notamPlanningInputs()])
    }

    function ensureMissionNotams(forSet) {
        var area = root.missionNotamQueryArea(root.activeMissionModelJson,
                        missionProfileWindow.notamPlanningInputs().notamSafetyBufferM)
        if (root.missionNotamSnapshotCovers(area)
                && Date.now() / 1000 - faaNmsClient.missionNotamSnapshotEpochS < root.missionNotamCacheSeconds)
            return true
        if (root.pendingMissionNotams) {
            if (!forSet)
                root.pendingMissionNotams.weather = true
            return false
        }
        var available = typeof faaNmsClient !== "undefined" && faaNmsClient !== null
        root.pendingMissionNotams = {
            model: root.activeMissionModelJson, missionId: root.missionId,
            version: root.manualMissionVersion, mode: root.lifecycleExpectedExecutionMode,
            manual: forSet, weather: !forSet, inputs: forSet ? root.manualInputKey() : "",
            area: area, previousId: available ? faaNmsClient.missionNotamSnapshotId : ""
        }
        // Missing credentials can fail synchronously inside queryMissionNotams.
        if (forSet)
            root.manualModelValidationStatus = "Загрузка NOTAM для района миссии…"
        if (!available || !area.valid)
            root.finishMissionNotams(false, available ? area.reason : "FAA_NMS_CLIENT_UNAVAILABLE")
        else
            faaNmsClient.queryMissionNotams(area.latitude, area.longitude, area.radiusNm)
        return false
    }

    function finishMissionNotams(success, message) {
        var request = root.pendingMissionNotams
        if (!request) return
        root.pendingMissionNotams = null
        var sameMission = request.model === root.activeMissionModelJson
                && request.missionId === root.missionId && request.mode === root.lifecycleExpectedExecutionMode
        var error = ""
        if (!success)
            error = "NOTAM · " + message
        else if (!root.missionNotamSnapshotCovers(request.area)
                 || request.previousId === faaNmsClient.missionNotamSnapshotId)
            error = "NOTAM · нет нового снимка для района миссии"
        if (request.manual && sameMission && root.missionState === "MANUAL"
                && request.version === root.manualMissionVersion && root.manualCompositionComplete) {
            if (request.inputs !== root.manualInputKey())
                root.manualModelValidationStatus = "Параметры миссии изменены · нажмите SET"
            else if (error)
                root.manualModelValidationStatus = error
            else
                rightPanel.calculateManualMission()
        }
        if (request.weather && missionProfileWindow.weatherAcquisitionStatus === "DOWNLOADS_READY_UNDECODED") {
            if (sameMission && error)
                missionProfileWindow.weatherAcquisitionMessage = error
            else
                missionProfileWindow.maybeEvaluateWeatherAutomatically()
        }
    }

    function activeNotamDataScope() {
        var area = root.missionNotamQueryArea(root.activeMissionModelJson)
        if (root.missionNotamSnapshotCovers(area))
            return "MISSION_AOI"
        return area.valid ? "MISSION_SNAPSHOT_REQUIRED" : "MAP_VIEWPORT"
    }

    // Display-only conservative spatial screening. Never filter planner or map inputs.
    function missionListNotams() {
        var records = root.activeNotamRecords() || []
        var timing = missionProfileWindow.notamPlanningInputs()
        var start = Date.parse(timing.plannedMissionStartUtc)
        var end = Date.parse(timing.plannedMissionEndUtc)
        if (Number.isFinite(start) && Number.isFinite(end) && end > start) {
            records = records.filter(function(record) {
                var from = Date.parse(String(record.effectiveStart || ""))
                var until = Date.parse(String(record.effectiveEnd || ""))
                return !(Number.isFinite(from) && from >= end)
                    && !(Number.isFinite(until) && until <= start)
            })
        }
        var doc
        try { doc = JSON.parse(String(root.activeMissionModelJson || "{}")) }
        catch (e) { return records }
        var points = []
        function collect(value, target) {
            if (!Array.isArray(value)) return
            if (value.length >= 2 && typeof value[0] === "number" && typeof value[1] === "number") {
                if (Number.isFinite(value[0]) && Number.isFinite(value[1])
                        && Math.abs(value[0]) <= 180 && Math.abs(value[1]) <= 90)
                    target.push(value)
                return
            }
            value.forEach(function(v) { collect(v, target) })
        }
        ;(doc.geometryObjects || []).forEach(function(o) { collect(o.coordinates, points) })
        var route = root.lifecycleCurrentRouteSnapshot
        if (route && String(route.missionId) === String(root.missionId))
            (route.waypoints || []).forEach(function(p) {
                var lon = Number(p.longitudeDeg), lat = Number(p.latitudeDeg)
                if (Number.isFinite(lon) && Number.isFinite(lat)) points.push([lon, lat])
            })
        if (points.length < 3) return records
        function bounds(p) {
            var b = [180, 90, -180, -90]
            p.forEach(function(v) {
                b[0] = Math.min(b[0], v[0]); b[1] = Math.min(b[1], v[1])
                b[2] = Math.max(b[2], v[0]); b[3] = Math.max(b[3], v[1])
            })
            return b
        }
        var b = bounds(points)
        var margin = Math.max(3704, Number(missionProfileWindow.notamPlanningInputs().notamSafetyBufferM) || 0)
        var dy = margin / 110000
        var dx = dy / Math.max(0.01, Math.cos(Math.min(89.9, Math.max(Math.abs(b[1]), Math.abs(b[3])) + dy) * Math.PI / 180))
        if (b[2] - b[0] > 180 || b[0] - dx < -180 || b[2] + dx > 180) return records
        return records.filter(function(record) {
            var g = record.geometry
            try { if (record.geometryJson) g = JSON.parse(record.geometryJson) }
            catch (e) { return true }
            if (!g || (g.type !== "Polygon" && g.type !== "MultiPolygon")) return true
            var p = []; collect(g.coordinates, p)
            if (!p.length) return true
            var n = bounds(p)
            if (n[2] - n[0] > 180) return true
            return n[0] <= b[2] + dx && n[2] >= b[0] - dx
                && n[1] <= b[3] + dy && n[3] >= b[1] - dy
        })
    }

    function activeNotamRecords() {
        if (typeof faaNmsClient === "undefined" || faaNmsClient === null)
            return []
        return root.activeNotamDataScope() === "MISSION_AOI"
                ? faaNmsClient.missionNotamRecords : faaNmsClient.notamRecords
    }

    function activeNotamSnapshotId() {
        if (typeof faaNmsClient === "undefined" || faaNmsClient === null)
            return ""
        return root.activeNotamDataScope() === "MISSION_AOI"
                ? faaNmsClient.missionNotamSnapshotId : faaNmsClient.notamSnapshotId
    }

    readonly property bool is3DMappingProfile: root.missionTemplateIds.indexOf("MT-02") >= 0
    // Example current automatic mission composition; supplied by mission/task aggregation in production.
    property var missionTemplateIndices: [0, 1, 7]
    property var missionTemplateIds: ["MT-01", "MT-02", "MT-08"]
    property string journalStatus: "READY"
    property string activeTool: bottomToolbar.activeTool
    // Entry flow: role authorization -> pilot task setup -> brief transition -> workspace.
    property bool roleSelectionVisible: true
    property bool taskCreationVisible: false
    property bool missionSplashVisible: false
    property string currentRole: ""
    readonly property bool uavPanelOpen: activeTool === "UAV"
    signal journalEvent(string eventType, int uavIndex, string decision)
    signal journalAppendRequested(string eventType, string missionId, int uavIndex, string decision)
    signal uavDecisionRequested(string decision, int uavIndex)
    signal workspaceContextRequested(string context)
    property string workspaceContext: bottomToolbar.activeTool
    // Shared non-operational integration fixture switch for ADMIN and VIRTUAL FLT.
    // Store only this test control here; it must never imply live-source availability.
    Settings {
        id: integrationSettings
        category: "BlueSkyPRO/ExternalIntegrations"
        property bool testStubsEnabled: true
    }
    property bool integrationTestStubsEnabled: integrationSettings.testStubsEnabled

    // Persist the operator-positioned alert overlay across application launches.
    Settings {
        id: alertOverlaySettings
        category: "BlueSkyPRO/AlertOverlay"
        property real x: 330
        property real y: 24
    }

    Rectangle {
        anchors.fill: parent
        color: "#050A12"
    }

    TopHeader {
        id: topHeader
        z: 100
        visible: root.activeTool !== "ADMIN"
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.headerHeight
        leftAnchorWidth: root.leftWidth
        rightAnchorWidth: root.rightWidth
        tabletVariant: false
        etd: root.displayedMissionTiming ? root.displayedMissionTiming.etd : "—"
        tot: root.displayedMissionTiming ? root.displayedMissionTiming.tot : "—"
        trip: root.displayedMissionTiming ? root.displayedMissionTiming.trip : "—"
        eta: root.displayedMissionTiming ? root.displayedMissionTiming.eta : "—"
        timingLabel: root.virtualExecutionEnabled ? "SIL · UTC" : "UTC"
        ready: root.missionReady
        tripLabel: root.virtualHeader ? root.virtualHeader.tripLabel : "TRIP"
        readinessTitle: root.virtualHeader ? root.virtualHeader.readinessTitle : "READY"
        readinessText: root.virtualHeader ? root.virtualHeader.readinessText : ""
        readinessTone: root.virtualHeader ? root.virtualHeader.readinessTone : ""
        readinessReviewEnabled: root.virtualExecutionEnabled
        onReadinessClicked: root.missionProfileOpen = true
        warningActive: root.systemMessageCount > 0
        warningCount: root.systemMessageCount
        onWarningClicked: {
            if (root.systemMessageCount > 0)
                root.headerAlertsOpen = !root.headerAlertsOpen
        }
    }

    Item {
        id: workspace
        anchors.top: root.activeTool === "ADMIN" ? parent.top : topHeader.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: root.activeTool === "ADMIN" ? parent.bottom : bottomToolbar.top

        LeftPanel {
            id: leftPanel
            z: 20
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            // TopHeader owns the shared horizontal separator.
            showTopBorder: false
            // The side panel is a content surface, not a framed overlay.
            // Keep its cards outlined, but remove the common outer perimeter.
            showRightBorder: true
            showLeftBorder: true
            // BottomToolbar owns the shared seam; avoid drawing a second line here.
            showBottomBorder: false
            visible: root.leftPanelOpen && root.activeTool !== "ADMIN"
            width: visible ? root.leftWidth : 0
            missionVisible: root.missionVisible
            missionCreationMode: root.missionCreationMode
            missionId: root.missionId
            missionReviewState: root.missionReviewState
            missionSummary: root.missionSummary
            missionTemplateIndices: root.missionTemplateIndices
            missionProfileActive: root.missionProfileOpen && root.activeTool !== "ADMIN"
            onMissionProfileRequested: root.missionProfileOpen = !root.missionProfileOpen
            onHideMissionRequested: root.missionState = "HIDDEN"
            onRestoreMissionRequested: root.missionState = "AUTO"
            onCreateMissionRequested: {
                root.missionState = "MANUAL"
                root.manualCompositionComplete = false
                root.manualSetRequested = false
                root.manualSetBlocked = false
                root.manualSetBaselineResultId = ""
                root.manualModelValidationStatus = "NOT_CHECKED"
                root.manualMissionModelJson = ""
                root.manualSelectedTemplateIds = []
                root.manualMissionVersion = Math.max(root.manualMissionVersion + 1, root.autoMissionVersion)
            }
            onManualTemplateSelectionCommitted: function(indices) {
                var nextIds = indices.map(function(index) {
                    return "MT-" + (index + 1 < 10 ? "0" : "") + String(index + 1)
                })
                root.manualSelectedTemplateIds = nextIds
                root.manualMissionVersion += 1
                // Any template change invalidates a prior check for the previous model.
                root.manualSetRequested = false
                root.manualSetBlocked = false
                root.manualSetBaselineResultId = ""
                root.manualCompositionComplete = false
                root.manualMissionModelJson = ""
                root.manualModelValidationStatus = "NOT_CHECKED"
                if (root.missionState === "VALIDATING")
                    root.missionState = "MANUAL"
            }
            onReturnToAutoRequested: {
                if (root.autoMissionModelStatus === "EXECUTION_MODE_CHANGED_REBUILD_REQUIRED")
                    root.buildAutoDraft()
                root.missionState = "AUTO"
            }
            onTaskCreationRequested: {
                root.taskCreationVisible = true
                root.missionSplashVisible = false
                root.missionProfileOpen = false
                root.headerAlertsOpen = false
            }
        }

        FlightChart {
            id: flightChart
            // The map viewport is independent of side-panel visibility.
            // Panels overlay the persistent map instead of resizing it.
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            missionVisible: root.missionVisible
            manualCreationMode: root.missionCreationMode
            manualCompositionComplete: root.manualCompositionComplete
            notamRecords: root.activeNotamRecords()
            notamSnapshotId: root.activeNotamSnapshotId()
            notamDataScope: root.activeNotamDataScope()
            leftPanelWidth: root.leftPanelOpen ? root.leftWidth : 0
            rightPanelWidth: root.rightPanelOpen ? root.rightWidth : 0
            useExternalMapState: true
            mapPanX: root.mapPanX
            mapPanY: root.mapPanY
            mapZoom: root.mapZoom
            // Preview route is visible only while its non-authoritative editor is open.
            routeCoordinates: root.silPreview
                    ? root.silPreview.waypoints.map(function(p, i) {
                        var screen = missionProfileWindow.visualTerrainScreen
                        return {waypointId:String(p.waypointId), longitudeDeg:p.longitudeDeg, latitudeDeg:p.latitudeDeg,
                                preview:true, routeVersion:String(root.silPreview.routeVersion),
                                elevationKey:root.silElevationKey,
                                transitOrigin:i === 0 && root.silTransitSketch ? root.silTransitSketch.origin : null,
                                selected:String(p.waypointId) === root.selectedRouteWaypointId,
                                editable:i > 0 && i < root.silPreview.waypoints.length-1,
                                terrainConflict: screen ? (screen.conflictSegments[i - 1] || "") : ""}
                    }) : typeof routeController !== "undefined" && routeController !== null
                && routeController.waypoints !== undefined && routeController.waypoints !== null
                ? routeController.waypoints.map(function(p) { return { waypointId: String(p.waypointId), longitudeDeg: Number(p.longitudeDeg), latitudeDeg: Number(p.latitudeDeg),
                    routeVersion:String(routeController.routeVersion), selected:String(p.waypointId) === root.selectedRouteWaypointId, editable:true } })
                : []
            localReplayPosition: root.localReplayPosition
            routeElevationCoordinates: {
                var plan = missionProfileWindow.terrainFollowingProfile
                return SilEditor.visualRouteElevationPayload(root.silPreview, {
                    status:missionProfileWindow.visualTerrainProfileStatus,
                    missionId:missionProfileWindow.visualTerrainProfileMissionId,
                    routeId:missionProfileWindow.visualTerrainProfileRouteId,
                    routeVersion:missionProfileWindow.visualTerrainProfileRouteVersion,
                    inputVersion:missionProfileWindow.visualTerrainProfileInputVersion,
                    snapshotId:missionProfileWindow.visualTerrainProfileSnapshotId,
                    followingStatus:plan ? plan.status : "",
                    transit:missionProfileWindow.transitPlan,
                    samples:missionProfileWindow.visualTerrainProfileSamples
                })
            }
            manualTemplateIds: root.manualSelectedTemplateIds
            selectedNotamId: rightPanel.selectedNotamId
            // ADMIN is a dedicated workspace. Keep map state in memory but suspend map rendering.
            visible: root.activeTool !== "ADMIN"
            onMapViewChangeRequested: function(panX, panY, zoom) {
                root.mapPanX = panX
                root.mapPanY = panY
                root.mapZoom = zoom
            }
            onManualCompositionCompleted: {
                root.manualCompositionComplete = true
                root.manualMissionVersion += 1
                root.manualSetRequested = false
                root.manualSetBlocked = false
                root.manualSetBaselineResultId = ""
                if (root.missionState === "VALIDATING")
                    root.missionState = "MANUAL"
            }
            onMapDoubleClicked: root.leftPanelOpen = false
        }

        // Expanded mission profile: route table and flight profile use the available workspace.
        MissionProfileWindow {
            id: missionProfileWindow
            visible: root.missionProfileOpen && root.activeTool !== "ADMIN"
            routeController: canonicalRouteController
            simulationPreview: root.silPreview
            transitSketch: root.silTransitSketch
            transitService: typeof silTransitServiceContext !== "undefined" ? silTransitServiceContext : null
            virtualPerformanceReference: root.silPreview ? root.virtualMapping : null
            localReplayPosition: root.localReplayPosition
            simulationLateralAlternatives: root.silPreview && !root.silPreview.manualDraft
                    && !root.silAutomaticAlternative ? (root.manualMt01Result.simulationLateralAlternatives || []) : []
            onLateralAlternativeAccepted: function(baseVersion, alternative) { root.acceptSilAlternative(baseVersion, alternative) }
            selectedWaypointId: root.selectedRouteWaypointId
            routeEditStatus: root.silEditStatus
            onWaypointSelected: function(version, waypointId, preview) { root.selectRoutePoint(version, waypointId, preview) }
            onPreviewEditRequested: function(version, operation) { root.editSilRoute(version, operation) }
            terrainDataService: typeof terrainDataServiceContext !== "undefined" ? terrainDataServiceContext : null
            terrainApiKey: typeof mapTilerApiKey !== "undefined" ? mapTilerApiKey : ""
            terrainCredentialSource: typeof mapTilerCredentialSource !== "undefined" ? mapTilerCredentialSource : "MISSING"
            missionId: root.missionId
            missionModelJson: root.activeMissionModelJson
            coverageBridge: typeof weatherCoverageBridge !== "undefined" ? weatherCoverageBridge : null
            forecastAvailabilityService: typeof gfsForecastAvailabilityService !== "undefined" ? gfsForecastAvailabilityService : null
            weatherDataService: typeof weatherDataServiceContext !== "undefined" ? weatherDataServiceContext : null
            weatherCalculationService: typeof weatherCalculationServiceContext !== "undefined" ? weatherCalculationServiceContext : null
            notamSnapshotBridge: typeof mt01MappingBridge !== "undefined" ? mt01MappingBridge : null
            ensureMissionNotams: function() { return root.ensureMissionNotams(false) }
            notamSnapshotParameters: ({
                notamRecords: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.missionNotamRecords : [],
                notamSnapshotId: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.missionNotamSnapshotId : "",
                notamSourceId: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null)
                    ? "FAA_NMS_" + faaNmsClient.environment : "",
                notamSourceVersion: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.missionNotamSnapshotId : "",
                notamSnapshotEpochS: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.missionNotamSnapshotEpochS : 0,
                notamQueryLatitude: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.missionNotamQueryLatitude : 0,
                notamQueryLongitude: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.missionNotamQueryLongitude : 0,
                notamQueryRadiusM: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.missionNotamQueryRadiusM : 0
            })
            routeObjectivePriorities: root.planningResult && root.planningResult.result
                                      ? (root.planningResult.result.objectivePriorities
                                         || root.planningResult.result.objective_priorities || [])
                                      : []
            missionSummary: root.missionSummary
            missionReviewState: root.missionReviewState
            missionTemplateIndices: root.missionTemplateIndices
            uavModel: root.virtualExecutionEnabled ? (root.virtualMapping ? [root.virtualMapping.aircraft] : []) : uavStatus.uavModel
            missionAssignments: root.virtualExecutionEnabled
                ? (root.virtualMapping ? [{ uavId: root.virtualMapping.vehicle.vehicleId, task: "MT-01 · Mavic 3E",
                     sector: "Камера Wide" }] : []) : root.missionAssignments
            selectedUavIndex: root.virtualExecutionEnabled ? (root.virtualMapping ? 0 : -1) : root.selectedUavIndex
            onUavSelectionRequested: function(index) { if (!root.virtualExecutionEnabled) root.selectedUavIndex = index }
            onCloseRequested: {
                // Close the profile only. Do not navigate to Task Creation.
                root.missionProfileOpen = false
                root.missionSplashVisible = false
                root.headerAlertsOpen = false
            }
            onApplyRequested: root.missionProfileOpen = false
            onMapRequested: {
                // Keep the canonical RouteController state intact. The MAP
                // workspace renders the same route and remains the editing surface.
                root.missionProfileOpen = false
                bottomToolbar.activateTool("MAP")
            }
        }

        Connections {
            target: rightPanel
            function onNotamSelectionRequested(notamId) {
                flightChart.centerOnNotam(notamId)
            }
        }

        Connections {
            target: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null)
                   ? faaNmsClient : null
            function onMissionNotamQueryFinished(success, message) {
                root.finishMissionNotams(success, message)
            }
        }

        Connections {
            target: manualGeometryBridge
            function onCompositionCompleteChanged() {
                root.manualCompositionComplete = manualGeometryBridge.compositionComplete
                root.manualMissionModelJson = ""
                root.manualModelValidationStatus = "NOT_CHECKED"
                root.manualMissionVersion += 1
                root.manualSetRequested = false
                root.manualSetBaselineResultId = ""
                if (root.missionState === "VALIDATING")
                    root.missionState = "MANUAL"
            }
            function onGeometryChanged() {
                root.manualMissionModelJson = ""
                root.manualModelValidationStatus = "NOT_CHECKED"
                root.manualMissionVersion += 1
                root.manualSetRequested = false
                root.manualSetBlocked = false
                root.manualSetBaselineResultId = ""
                if (root.missionState === "VALIDATING")
                    root.missionState = "MANUAL"
            }
        }

        Connections {
            target: planningBridge
            function onResultChanged() {
                root.syncPlanningRouteCandidate()
                if (root.missionState === "VALIDATING" && root.planningResult
                        && String(root.planningResult.resultId || "") !== root.manualSetBaselineResultId) {
                    if (!root.manualSetSucceeded) {
                        // Failed or blocked checks return to editable manual setup.
                        root.missionState = "MANUAL"
                        root.manualSetRequested = false
                    }
                }
            }
        }

        Connections {
            target: root
            function onMissionIdChanged() {
                root.syncPlanningRouteCandidate()
            }
        }

        ThreeDMappingProfile {
            id: threeDMappingProfile
            // 3D-specific overlay is disabled here; the canonical mission profile owns the route table.
            visible: false
            missionId: root.missionId
            missionSummary: root.missionSummary
            uavModel: root.virtualExecutionEnabled ? (root.virtualMapping ? [root.virtualMapping.aircraft] : []) : uavStatus.uavModel
            selectedUavIndex: root.virtualExecutionEnabled ? (root.virtualMapping ? 0 : -1) : root.selectedUavIndex
            planningResult: root.planningResult
            onCloseRequested: root.missionProfileOpen = false
            onApplyRequested: root.missionProfileOpen = false
        }

        ToolContext {
            id: toolContext
            anchors.left: leftPanel.right
            anchors.right: rightPanel.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            // Do not replace the map workspace while creating a mission.
            visible: !root.missionCreationMode && root.activeTool !== "MAP" && root.activeTool !== "UAV"
                     && root.activeTool !== "ADMIN" && root.activeTool !== "VIRTUAL FLT"
            contextName: root.activeTool
            selectedUavIndex: root.selectedUavIndex
            selectedUavId: root.selectedUavId
            contextSubtitle: root.activeTool === "UAV" ? "SELECT UAV / CONTROL / C2 / CONFIGURATION" : root.activeTool === "ADMIN" ? "SYSTEM ADMINISTRATION / ENGINEER / TECHNICIAN" : root.activeTool === "FPV" ? "VIDEO + FLIGHT DATA + CONTROL TRANSFER" : "SIMULATION / VIRTUAL UAV"
            sections: root.activeTool === "UAV"
                      ? ["UAV SELECTION", "CONTROL / C2", "UAV CONFIGURATION", "NAVIGATION", "ENERGY", "PAYLOAD / EQUIPMENT", "MAINTENANCE", "DIAGNOSTICS"]
                      : root.activeTool === "ADMIN"
                      ? ["USERS", "ROLES & ACCESS", "SYSTEM SETTINGS", "INTEGRATIONS", "DATA & SYNC", "DOCUMENTS", "AUDIT LOG"]
                      : root.activeTool === "FPV"
                      ? ["UAV SELECTION", "CONTROL STATION", "CONTROL MAPPING", "C2 / VIDEO STATE", "MANUAL CONTROL", "RETURN TO AUTO"]
                      : ["VIRTUAL UAV", "SIMULATION", "ENVIRONMENT", "SCENARIOS", "PLANNED / SIMULATED / ACTUAL", "RESULTS"]
        }

        AdminWorkspace {
            anchors.fill: parent
            z: 40
            // Entering ADMIN must work from manual mission editing too.
            // This is a full workspace switch, not a floating layer over the map.
            visible: root.activeTool === "ADMIN"
            onExitRequested: {
                root.taskCreationVisible = false
                root.missionSplashVisible = false
                root.roleSelectionVisible = true
                bottomToolbar.activateTool("MAP")
            }
        }

        // Virtual Flight uses the same map and HMI as normal operations.
        // The only mode-specific visual indicator is a subtle, non-interactive watermark.
        Item {
            id: virtualFlightOverlay
            anchors.left: leftPanel.right
            anchors.right: rightPanel.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            visible: root.virtualExecutionEnabled && root.activeTool === "VIRTUAL FLT"
            z: 10
            clip: true

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "VIRTUAL FLIGHT"
                    color: "#B8E8F7"
                    opacity: 0.30
                    font.family: "Roboto"
                    font.pixelSize: Math.max(22, Math.min(34, parent.width * 0.035))
                    font.bold: false
                    font.letterSpacing: 3
                    horizontalAlignment: Text.AlignHCenter
                    style: Text.Outline
                    styleColor: "#182C3B"
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "MODE: VIRTUAL / LIFECYCLE: " + root.lifecycleReadinessStatus
                          + " / PROVENANCE: " + (root.lifecycleExecutionProvenance || "UNBOUND")
                    color: "#B8E8F7"
                    opacity: 0.72
                    font.family: "Roboto"
                    font.pixelSize: 10
                    horizontalAlignment: Text.AlignHCenter
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.localPreviewMode
                    text: root.localReplayPosition
                        ? "VISUAL PREVIEW ×" + root.localPreviewRate + " · " + root.localPreviewStatus
                            + " · " + SilEditor.formatElapsedHms(root.localPreviewElapsedS)
                            + " · АКБ " + root.localReplayPosition.remainingPercent.toFixed(1) + "%"
                        : root.localPreviewState.reason
                    color: root.localPreviewState.available ? "#64FF00" : "#FFD166"
                    font.family: "Roboto"
                    font.pixelSize: 10
                    horizontalAlignment: Text.AlignHCenter
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: root.lifecycleExecutionProvenance !== "SIL_FIXTURE"
                    text: "SIMULATOR EXECUTION NOT ADMITTED — SIL VEHICLE BINDING REQUIRED"
                    color: "#FFD166"
                    opacity: 0.82
                    font.family: "Roboto"
                    font.pixelSize: 9
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        RightPanel {
            id: rightPanel
            pointService: typeof pilotPointWeather !== "undefined" ? pilotPointWeather : null
            compassWeatherActive: flightChart.compassWeatherActive
            weatherCenter: flightChart.compassWeatherActive ? flightChart.compassOrigin : flightChart.weatherCenter
            routeWindState: missionProfileWindow.weatherAcquisitionStatus
            routeWindMessage: missionProfileWindow.weatherAcquisitionMessage
            routeWindResult: missionProfileWindow.weatherAssessmentResult
            onWindProfileRequested: root.missionProfileOpen = true
            z: 20
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            // A zero-width panel does not clip its children: hide the whole
            // component when collapsed so buttons/text/popups cannot leak
            // into the Flight Chart.
            visible: root.rightPanelOpen && root.activeTool !== "ADMIN"
            width: visible ? root.rightWidth : 0
            // RightPanel is already anchored above the BottomToolbar; do not subtract the toolbar twice.
            bottomInset: 0
            // Match the left panel's shared-edge ownership: header and toolbar draw the horizontal seams.
            showTopBorder: false
            showBottomBorder: false
            showLeftBorder: true
            showRightBorder: true
            missionReady: root.missionReady
            missionReleased: root.missionReleased
            virtualPreviewMode: root.localPreviewMode
            virtualPreviewAvailable: root.localPreviewState.available
            virtualPreviewRunning: root.localPreviewRunning
            virtualPreviewReason: root.localPreviewState.reason
            virtualSystemMessages: root.virtualHeaderMessages
            onVirtualPreviewRequested: root.startOrStopLocalPreview()
            geometryUi: flightChart.geometryUi
            onGeometryCommand: function(command, value) { flightChart.geometryCommand(command, value) }
            pilotActions: root.pilotChecklistActions
            readinessStatus: root.lifecycleReadinessStatus
            notamRecords: root.missionListNotams()
            notamSnapshotId: root.activeNotamSnapshotId()
            warningActive: root.warningActive
            manualCreationMode: root.missionCreationMode
            manualCompositionComplete: root.manualCompositionComplete
            manualValidationStarted: root.manualValidationStarted || root.pendingMissionNotams !== null
            manualValidationSucceeded: root.manualSetSucceeded
            manualSetBlocked: root.manualSetBlocked
            manualModelValidationStatus: root.manualModelValidationStatus
            onSetManualMissionRequested: {
                if (root.pendingMissionNotams || root.missionState !== "MANUAL")
                    return
                // Build the typed Common Mission Model from the exact geometry
                // currently published by the map. This validates structure only;
                // it does not calculate a route or authorize flight.
                var missionContext = root.draftContext(root.manualSelectedTemplateIds, true)
                var modelResult = manualMissionModelAdapter.buildMissionV2(
                            manualGeometryBridge.geometryJson,
                            root.manualSelectedTemplateIds,
                            root.missionId,
                            root.manualMissionVersion,
                            root.manualCompositionComplete,
                            missionContext)
                root.manualMissionModelJson = modelResult.valid
                        ? String(modelResult.missionModelJson || "") : ""
                if (modelResult.valid
                        && !root.synchronizeDraftLifecycle(root.manualMissionModelJson)) {
                    root.manualModelValidationStatus = "LIFECYCLE_DRAFT_REGISTRATION_FAILED"
                    root.manualSetRequested = false
                    root.manualSetBlocked = true
                    root.missionState = "MANUAL"
                    return
                }
                if (!modelResult.valid) {
                    root.manualModelValidationStatus = modelResult.errors.join(", ")
                    root.manualSetRequested = false
                    root.manualSetBlocked = true
                    root.missionState = "MANUAL"
                    return
                }

                if (root.manualSelectedTemplateIds.indexOf("MT-01") < 0) {
                    root.manualModelValidationStatus = "TEMPLATE_PIPELINE_NOT_CONNECTED"
                    root.manualSetRequested = false
                    root.manualSetBlocked = true
                    root.missionState = "MANUAL"
                    return
                }

                root.manualSetRequested = false
                root.manualSetBlocked = true
                if (root.virtualMapping)
                    missionProfileWindow.seedVirtualMissionWindow()
                if (root.ensureMissionNotams(true))
                    rightPanel.calculateManualMission()
            }

            function calculateManualMission() {
                // Invoke the real MT-01 planning bridge with the same v2 mission
                // aggregate produced by the editor. Missing assignments and
                // unverified equipment are returned as explicit blockers.
                var planningParameters = Object.assign(
                            {}, root.activeCameraParameters || ({}),
                            missionProfileWindow.notamPlanningInputs(),
                            missionProfileWindow.notamSnapshotParameters)
                root.manualMt01Result = mt01MappingBridge.calculate(
                            root.manualMissionModelJson,
                            planningParameters)
                if (root.manualMt01Result.executionMode !== undefined
                        && String(root.manualMt01Result.executionMode)
                           !== root.lifecycleExpectedExecutionMode) {
                    root.manualModelValidationStatus = "MISSION_EXECUTION_MODE_MISMATCH"
                    root.manualSetRequested = false
                    root.manualSetBlocked = true
                    root.missionState = "MANUAL"
                    return
                }
                if (root.manualMt01Result.executionMode === "VIRTUAL"
                        && (root.manualMt01Result.releaseTarget !== "SIMULATOR_ONLY"
                            || root.manualMt01Result.esorvdSubmissionAllowed !== false)) {
                    root.manualModelValidationStatus = "VIRTUAL_EXTERNAL_RELEASE_PATH_FORBIDDEN"
                    root.manualSetRequested = false
                    root.manualSetBlocked = true
                    root.missionState = "MANUAL"
                    return
                }
                // Hand the MT-01 output to the canonical typed RouteController.
                // This is candidate ingestion only: it deliberately remains
                // CANDIDATE_UNVALIDATED until the optimizer and safety validators
                // attest the exact route/input lineage.
                var findings = (root.manualMt01Result.findings || []).slice()
                var mt01RouteCandidate = root.manualMt01Result.routeCandidate
                if (root.manualMt01Result.routeCandidateAvailable === true
                        && mt01RouteCandidate !== undefined
                        && mt01RouteCandidate !== null) {
                    if (typeof routeController === "undefined" || routeController === null) {
                        findings.push("MT01_CANONICAL_ROUTE_CONTROLLER_UNAVAILABLE")
                    } else if (String(mt01RouteCandidate.missionId || "") !== String(root.missionId)
                               || String(mt01RouteCandidate.missionVersion || "")
                                  !== String(root.manualMissionVersion)) {
                        routeController.clear()
                        findings.push("MT01_ROUTE_CANDIDATE_MISSION_LINEAGE_MISMATCH")
                    } else if (!routeController.loadCandidate(mt01RouteCandidate)) {
                        findings.push("MT01_ROUTE_CANDIDATE_HANDOFF_REJECTED: "
                                       + String(routeController.validationReason || "UNKNOWN"))
                    }
                } else if (typeof routeController !== "undefined" && routeController !== null) {
                    // Do not leave a previous route attached to a newly assessed
                    // MT-01 mission when the current calculation has no candidate.
                    routeController.clear()
                }
                root.manualModelValidationStatus =
                        String(root.manualMt01Result.status || "NEEDS_INPUT")
                        + (findings.length > 0 ? ": " + findings.join("; ") : "")
                if (root.virtualMapping && findings.indexOf("VEHICLE_CONFIGURATION_NOT_VALIDATED") >= 0
                        && findings.indexOf("CAMERA_EQUIPMENT_NOT_VERIFIED") >= 0)
                    root.manualModelValidationStatus =
                            "Mavic 3E · Камера Wide назначена. Требуется проверка конфигурации и камеры.\n"
                            + root.manualModelValidationStatus
                root.manualSetRequested = false
                root.manualSetBlocked = true
                root.missionState = "MANUAL"
            }
            onStartMissionRequested: root.leftPanelOpen = false
        }

        // Floating alert review stays entirely on the map; opening a message never opens the right panel.
        // Drag the header to reposition; the last position is persisted in Settings.
        Item {
            id: alertOverlay
            visible: root.headerAlertsOpen
                     && !root.roleSelectionVisible
                     && !root.taskCreationVisible
                     && !root.missionSplashVisible
                     && rightPanel.visibleSystemMessages().length > 0
            x: alertOverlaySettings.x
            y: alertOverlaySettings.y
            width: Math.max(180, Math.min(380, workspace.width - 24))
            height: alertOverlayHeader.height + 8
                    + (rightPanel.selectedInformationMessage
                       ? alertDetails.implicitHeight
                       : alertCards.implicitHeight)
                    + 12
            z: 90

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: "#08111D"
                border.color: "#236078"
                border.width: 1
                antialiasing: true
            }

            Rectangle {
                id: alertOverlayHeader
                x: 1
                y: 1
                width: parent.width - 2
                height: 30
                radius: 7
                color: "#0B1B2B"

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: rightPanel.selectedInformationMessage
                          ? rightPanel.selectedInformationMessage.kind
                          : "ALERTING"
                    color: "#FFFFFF"
                    font.family: "Roboto"
                    font.pixelSize: 14
                    font.bold: false
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: rightPanel.selectedInformationMessage ? "‹" : "⠿"
                    color: "#32FFFF"
                    font.pixelSize: 18
                    visible: !rightPanel.selectedInformationMessage
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.SizeAllCursor
                    drag.target: alertOverlay
                    drag.minimumX: 0
                    drag.maximumX: Math.max(0, workspace.width - alertOverlay.width)
                    drag.minimumY: 0
                    drag.maximumY: Math.max(0, workspace.height - alertOverlay.height)
                    onReleased: {
                        alertOverlaySettings.x = alertOverlay.x
                        alertOverlaySettings.y = alertOverlay.y
                    }
                }
            }

            Column {
                id: alertCards
                visible: !rightPanel.selectedInformationMessage
                x: 8
                y: 38
                width: parent.width - 16
                spacing: 6

                Repeater {
                    model: rightPanel.visibleSystemMessages()

                    delegate: Item {
                        width: alertCards.width
                        height: alertText.implicitHeight + 18

                        Rectangle {
                            anchors.fill: parent
                            radius: 4
                            color: "#000000"
                            border.width: 1
                            border.color: modelData.severity === "critical" ? "#FF1E14"
                                          : modelData.severity === "warning" ? "#FFD339"
                                          : "#236078"
                        }

                        Text {
                            id: alertText
                            x: 8
                            y: 5
                            width: parent.width - 16
                            text: (modelData.kind === "FAILURE" ? "✕  " :
                                   modelData.kind === "WARNING" ? "⚠  " : "•  ")
                                  + modelData.kind + "\n" + modelData.title
                            color: "#FFFFFF"
                            font.family: "Roboto"
                            font.pixelSize: 13
                            lineHeight: 1.15
                            wrapMode: Text.Wrap
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: rightPanel.openSystemMessage(modelData)
                        }
                    }
                }
            }

            Column {
                id: alertDetails
                visible: !!rightPanel.selectedInformationMessage
                x: 12
                y: 38
                width: parent.width - 24
                spacing: 8

                Text {
                    width: parent.width
                    text: rightPanel.selectedInformationMessage
                          ? rightPanel.selectedInformationMessage.title : ""
                    color: "#FFFFFF"
                    font.family: "Roboto"
                    font.pixelSize: 14
                    font.bold: false
                    wrapMode: Text.Wrap
                }

                Text {
                    width: parent.width
                    text: rightPanel.interventionMode
                          ? "ТРЕБУЕТСЯ ДЕЙСТВИЕ ПИЛОТА"
                          : (rightPanel.selectedInformationMessage
                             ? rightPanel.selectedInformationMessage.detail : "")
                    color: "#D8E4EF"
                    font.family: "Roboto"
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }

                Text {
                    visible: !!rightPanel.selectedInformationMessage
                             && rightPanel.selectedInformationMessage.requiresIntervention
                    width: parent.width
                    text: rightPanel.selectedInformationMessage
                          ? rightPanel.selectedInformationMessage.action : ""
                    color: "#32FFFF"
                    font.family: "Roboto"
                    font.pixelSize: 13
                    wrapMode: Text.Wrap
                }

                Row {
                    width: parent.width
                    spacing: 8

                    Rectangle {
                        visible: !!rightPanel.selectedInformationMessage
                                 && rightPanel.selectedInformationMessage.requiresIntervention
                                 && !rightPanel.interventionMode
                        width: (parent.width - parent.spacing) * 0.58
                        height: 30
                        radius: 3
                        color: "#0B1B2B"
                        border.color: "#32FFFF"

                        Text {
                            anchors.fill: parent
                            text: "К ДЕЙСТВИЮ"
                            color: "#32FFFF"
                            font.family: "Roboto"
                            font.pixelSize: 10
                            font.bold: false
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                rightPanel.interventionMode = true
                                rightPanel.pilotInterventionRequested(
                                    rightPanel.selectedInformationMessage.id)
                            }
                        }
                    }

                    Rectangle {
                        width: (rightPanel.selectedInformationMessage
                                && rightPanel.selectedInformationMessage.requiresIntervention
                                && !rightPanel.interventionMode)
                               ? (parent.width - parent.spacing) * 0.42
                               : parent.width
                        height: 30
                        radius: 3
                        color: "transparent"
                        border.color: "#7F7F7F"

                        Text {
                            anchors.fill: parent
                            text: rightPanel.selectedInformationMessage
                                  && (rightPanel.selectedInformationMessage.persistent
                                      || (rightPanel.selectedInformationMessage.requiresIntervention
                                          && !rightPanel.interventionMode))
                                  ? "НАЗАД" : "ПОДТВЕРДИТЬ"
                            color: "#D8E4EF"
                            font.family: "Roboto"
                            font.pixelSize: 10
                            font.bold: false
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (rightPanel.selectedInformationMessage
                                    && rightPanel.selectedInformationMessage.requiresIntervention
                                    && !rightPanel.interventionMode) {
                                    rightPanel.selectedInformationMessage = null
                                } else {
                                    rightPanel.acknowledgeInformationMessage()
                                    if (rightPanel.visibleSystemMessages().length === 0)
                                        root.headerAlertsOpen = false
                                }
                            }
                        }
                    }
                }
            }

            Component.onCompleted: {
                x = Math.max(0, Math.min(workspace.width - width, alertOverlaySettings.x))
                y = Math.max(0, Math.min(workspace.height - height, alertOverlaySettings.y))
            }
            onWidthChanged: x = Math.max(0, Math.min(workspace.width - width, x))
            onHeightChanged: y = Math.max(0, Math.min(workspace.height - height, y))
        }

        // Keep fleet and side panels in the same coordinate space so anchors
        // resolve correctly. Cards are centered within the available workspace.
        UAVFleetPanel {
            id: uavStatus
            visible: root.uavPanelOpen
            z: 20
            virtualMode: root.virtualExecutionEnabled
            virtualCard: root.virtualUavCard
            selectedIndex: root.selectedUavIndex
            onUavSelected: {
                if (!root.virtualExecutionEnabled) root.selectedUavIndex = index
                root.contextOverlayOpen = false
            }
            onUavDoubleClicked: {
                if (root.virtualExecutionEnabled) {
                    if (root.virtualUavCard) root.missionProfileOpen = true
                    root.contextOverlayOpen = false
                } else {
                    root.selectedUavIndex = index
                    root.contextOverlayOpen = true
                }
            }
            anchors.left: leftPanel.right
            anchors.right: rightPanel.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
        }

        // Keep the overlay in the same coordinate space as the UAV fleet.
        ContextOverlay {
            id: contextOverlay
            visible: !root.virtualExecutionEnabled && root.contextOverlayOpen && root.selectedUavIndex >= 0
            uavIndex: root.selectedUavIndex
            uavId: root.selectedUavId
            // Match the selected card's width, then clamp to the workspace.
            width: Math.max(minWidth, Math.min(maxWidth,
                uavStatus.cardRect(root.selectedUavIndex).width, parent.width - 16))
            height: implicitHeight
            x: {
                var card = uavStatus.cardRect(root.selectedUavIndex)
                var cardCenterX = uavStatus.x + card.x + card.width / 2
                return Math.max(8, Math.min(parent.width - width - 8, cardCenterX - width / 2))
            }
            y: {
                var card = uavStatus.cardRect(root.selectedUavIndex)
                var cardTop = uavStatus.y + card.y
                var above = cardTop - height - 8
                // Prefer directly above the affected card; if space is limited,
                // place it over the card while keeping the whole panel in view.
                return above >= 8 ? above
                                  : Math.max(8, Math.min(parent.height - height - 8,
                                        cardTop + (card.height - height) / 2))
            }
            z: 30
            onDecisionRequested: if (!root.virtualExecutionEnabled) root.uavDecisionRequested(decision, uavIndex)
            onContextClosed: root.contextOverlayOpen = false
        }
    }

    BottomToolbar {
        id: bottomToolbar
        virtualExecutionEnabled: root.virtualExecutionEnabled
        visible: root.activeTool !== "ADMIN"
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: root.toolbarHeight
        leftOpen: root.leftPanelOpen
        rightOpen: root.rightPanelOpen
        onLeftPanelToggleRequested: root.leftPanelOpen = !root.leftPanelOpen
        onRightPanelToggleRequested: root.rightPanelOpen = !root.rightPanelOpen
        onToolActivated: {
            if (tool === "VIRTUAL FLT")
                root.virtualExecutionEnabled = !root.virtualExecutionEnabled
            root.contextOverlayOpen = false
            if (tool === "MAP") {
                // MAP toggles both side panels as one workspace control:
                // hide both when either is open; restore both on the next press.
                var showPanels = !(root.leftPanelOpen || root.rightPanelOpen)
                root.leftPanelOpen = showPanels
                root.rightPanelOpen = showPanels
            }
            if (tool === "ADMIN") {
                // Hide flight-only overlays but preserve the mission and geometry
                // so returning to MAP does not discard operator work.
                root.headerAlertsOpen = false
                root.taskCreationVisible = false
                root.missionSplashVisible = false
                root.missionProfileOpen = false
            }
        }
    }

    // Authorization is the first screen. Pilot proceeds to task composition.
    RoleSelection {
        id: roleSelection
        anchors.fill: parent
        z: 1000
        visible: root.roleSelectionVisible
        onContinueRequested: function(role) {
            root.currentRole = role
            root.roleSelectionVisible = false
            if (role === "PILOT") {
                root.taskCreationVisible = true
            } else if (role === "ADMIN") {
                bottomToolbar.activateTool("ADMIN")
            } else {
                bottomToolbar.activateTool("UAV")
            }
        }
    }

    // Tablet-first task setup: all approved mission templates and the on-screen keyboard.
    TaskCreation {
        id: taskCreation
        anchors.fill: parent
        z: 1001
        visible: root.taskCreationVisible
        onMissionSetRequested: function(templateIndices, taskText, templateIds) {
            root.missionTemplateIndices = templateIndices
            root.missionTemplateIds = templateIds
            root.missionTaskDescription = taskText.trim()
            root.missionTaskModuleAdvice = taskCreation.confirmedModuleAdvice
            root.missionSummary = taskText.trim().length > 0
                                  ? taskText.trim()
                                  : "Выбрано шаблонов: " + templateIndices.length

            root.buildAutoDraft()
            root.missionState = "AUTO"
            root.taskCreationVisible = false
            root.missionSplashVisible = true
            missionTransition.restart()
        }
    }

    // Short visual hand-off before the main map workspace appears.
    Timer {
        id: missionTransition
        interval: 1000
        repeat: false
        onTriggered: root.missionSplashVisible = false
    }

    Rectangle {
        anchors.fill: parent
        z: 1002
        visible: root.missionSplashVisible
        color: "#050A12"

        Column {
            anchors.centerIn: parent
            spacing: 18
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "BlueSky PRO"
                color: "#E5F0FA"
                font.family: "Roboto"
                font.pixelSize: 38
                font.bold: false
            }
            Rectangle {
                width: 220
                height: 2
                color: "#20C8F4"
                anchors.horizontalCenter: parent.horizontalCenter
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "ФОРМИРОВАНИЕ МИССИИ"
                color: "#9FB4C9"
                font.family: "Roboto"
                font.pixelSize: 15
                font.letterSpacing: 2
            }
        }
    }

}
