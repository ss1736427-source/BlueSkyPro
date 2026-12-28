import QtQuick
import QtQuick.Controls
import QtCore

Item {
    id: root

    // Prevent child controls from painting outside the panel when its
    // width is collapsed to zero by MainContent.
    clip: true
    implicitWidth: 270

    // MainContent anchors the workspace above BottomToolbar, so the panel's
    // height already excludes the toolbar. Do not subtract the toolbar twice.
    property int bottomInset: 0
    onHeightChanged: Qt.callLater(root.reflowPanelPositions)

    property color bg: "#08111D"
    property color text: "#FFFFFF"
    property color secondary: "#BFBFBF"
    property color muted: "#7F7F7F"
    property color green: "#64FF00"
    property color amber: "#FFD339"
    property color red: "#FF1E14"
    property color cyan: "#32FFFF"
    property color divider: "#7F7F7F"

    // Match LeftPanel outline; shared top/bottom seams are owned by header/toolbar.
    property bool showTopBorder: true
    property bool showRightBorder: true
    property bool showBottomBorder: true
    property bool showLeftBorder: true

    // Contextual validation is not shown until automatic revalidation succeeds.
    property bool validationConfirmationRequired: false
    property bool manualCreationMode: false
    property bool manualCompositionComplete: false
    property bool manualValidationStarted: false
    property bool manualValidationSucceeded: false
    property bool manualSetBlocked: false
    property string manualModelValidationStatus: "NOT_CHECKED"
    property bool missionReady: false
    property bool missionReleased: false
    property bool virtualPreviewMode: false
    property bool virtualPreviewAvailable: false
    property bool virtualPreviewRunning: false
    property string virtualPreviewReason: ""
    readonly property bool startControlEnabled: virtualPreviewMode
            ? (virtualPreviewAvailable || virtualPreviewRunning) : missionReleased
    property var pilotActions: []
    property string readinessStatus: "BLOCKED"
    property bool warningActive: true

    Settings {
        id: panelOrderSettings
        category: "BlueSkyPRO/RightPanel"
        property string orderCsv: "Checklist,Flight Conditions,Alerting,ATC"
        property string positionCsv: "Checklist=54,Flight Conditions=293,Alerting=400,ATC=499"
        property int freePositionLayoutVersion: 0
        property bool fixedSections: true
    }

    property var panelOrder: panelOrderSettings.orderCsv.split(",")
    property bool fixedSections: panelOrderSettings.fixedSections
    property string draggingPanel: ""
    property real dragVisualY: 0
    property real dragGrabOffsetY: 0
    property var panelPositions: ({})
    property var fixedVisualPositions: ({})

    function loadPanelPositions() {
        var result = {}
        var entries = panelOrderSettings.positionCsv.split(",")
        for (var i = 0; i < entries.length; ++i) {
            var parts = entries[i].split("=")
            if (parts.length === 2 && parts[0] !== "")
                result[parts[0]] = Number(parts[1])
        }

        // Backfill missing positions from the current visual order.
        var y = 54
        var required = ["Checklist", "Flight Conditions", "Alerting", "ATC"]
        for (var j = 0; j < required.length; ++j) {
            var key = required[j]
            if (result[key] === undefined) {
                result[key] = y
                y += panelHeight(key) + 10
            }
        }
        // One-time migration: place ATC at the true lower edge instead of
        // the old packed-stack position. Future operator positions are preserved.
        if (panelOrderSettings.freePositionLayoutVersion < 2) {
            if (panelVisible("ATC"))
                result["ATC"] = Math.max(54, root.height - bottomInset - 8 - panelHeight("ATC"))
            panelOrderSettings.freePositionLayoutVersion = 2
        }

        panelPositions = result
        savePanelPositions()
    }

    function savePanelPositions() {
        var required = ["Checklist", "Flight Conditions", "Alerting", "ATC"]
        var entries = []
        for (var i = 0; i < required.length; ++i) {
            var key = required[i]
            var value = panelPositions[key]
            if (value !== undefined)
                entries.push(key + "=" + Math.round(value))
        }
        panelOrderSettings.positionCsv = entries.join(",")
        panelOrderSettings.sync()
    }

    function panelPositionY(key) {
        var value = root.fixedSections && fixedVisualPositions[key] !== undefined ? fixedVisualPositions[key] : panelPositions[key]
        if (value === undefined)
            return panelBaseY(key)
        return value
    }

    function beginPanelDrag(key, pressRootY) {
        if (root.fixedSections || !panelVisible(key))
            return

        draggingPanel = key
        var storedY = panelPositionY(key)
        dragGrabOffsetY = pressRootY - storedY
        dragVisualY = storedY
    }

    function updatePanelDrag(key, currentRootY) {
        if (draggingPanel !== key)
            return

        var maxY = Math.max(54, root.height - bottomInset - 8 - panelHeight(key))
        dragVisualY = Math.max(54, Math.min(maxY, currentRootY - dragGrabOffsetY))
    }

    function saveNormalizedPositions(items) {
        var next = {}
        var keys = ["Checklist", "Flight Conditions", "Alerting", "ATC"]

        for (var i = 0; i < keys.length; ++i)
            next[keys[i]] = panelPositions[keys[i]]

        for (var j = 0; j < items.length; ++j)
            next[items[j].key] = Math.round(items[j].y)

        panelPositions = next
        savePanelPositions()
    }

    // Keep all visible panels separated by a fixed gap while preserving
    // their current vertical order. The available area ends above the
    // overlaid BottomToolbar.
    // Preserve operator-selected positions. Only clamp to the visible work area
    // and repair genuine collisions; never repack the whole stack.
    function reflowPanelPositions() {
        if (draggingPanel !== "")
            return

        // Keep positions untouched while detail mode is open. A deferred reflow
        // runs after Back restores the full-size panels.
        if (root.selectedOperationalTool !== "") return

        var keys = ["Checklist", "Flight Conditions", "Alerting", "ATC"]
        var top = 54
        var bottomLimit = Math.max(top, root.height - bottomInset - 8)
        var items = []

        for (var i = 0; i < keys.length; ++i) {
            var key = keys[i]
            if (panelVisible(key))
                items.push({ key: key, y: panelPositions[key] === undefined ? panelBaseY(key) : panelPositions[key], h: panelHeight(key) })
        }

        // FIXED means saved panel positions are operator-controlled and must
        // not be rewritten merely because a tool opens or its content changes.
        // Keep ATC at the workspace bottom and clamp for a resized window, but
        // do not sort/repack cards in this mode. Detailed content is scrollable.
        if (root.fixedSections) {
            var fixedPositions = {}
            var fixedKeys = ["Checklist", "Flight Conditions", "Alerting", "ATC"]
            for (var f = 0; f < fixedKeys.length; ++f)
                fixedPositions[fixedKeys[f]] = panelPositions[fixedKeys[f]]
            // Detail mode temporarily changes card heights. On return, restore
            // the saved layout but resolve collisions introduced by full-size cards.
            for (var a = 0; a < items.length; ++a)
                items[a].y = Math.max(top, Math.min(bottomLimit - items[a].h, items[a].y))
            items.sort(function(a, b) { return a.y - b.y })
            var fixedGap = 10
            for (var b = 1; b < items.length; ++b) {
                var minimumY = items[b - 1].y + items[b - 1].h + fixedGap
                if (items[b].y < minimumY) items[b].y = minimumY
            }
            for (var d = items.length - 1; d >= 0; --d) {
                var current = items[d]
                if (current.key === "ATC") current.y = bottomLimit - current.h
                if (d < items.length - 1) {
                    var maxCurrentY = items[d + 1].y - fixedGap - current.h
                    if (current.y > maxCurrentY) current.y = Math.max(top, maxCurrentY)
                }
            }
            for (var e = 0; e < items.length; ++e)
                fixedPositions[items[e].key] = Math.round(items[e].y)
            // Temporary collision offsets must never overwrite locked anchors.
            fixedVisualPositions = fixedPositions
            return
        }

        fixedVisualPositions = ({})
        // Clamp saved positions first.
        for (var j = 0; j < items.length; ++j)
            items[j].y = Math.max(top, Math.min(bottomLimit - items[j].h, items[j].y))

        // Repair only real overlaps, keeping the existing order and free gaps.
        items.sort(function(a, b) { return a.y - b.y })
        var gap = 10
        for (var k = 1; k < items.length; ++k) {
            var requiredY = items[k - 1].y + items[k - 1].h + gap
            if (items[k].y < requiredY)
                items[k].y = requiredY
        }

        // If the repaired stack exceeds the bottom, move only the affected
        // lower cards upward as far as possible; do not repack the entire stack.
        if (items.length > 0) {
            var lastBottom = items[items.length - 1].y + items[items.length - 1].h
            if (lastBottom > bottomLimit) {
                for (var m = items.length - 1; m >= 0 && lastBottom > bottomLimit; --m) {
                    var maxY = bottomLimit - items[m].h
                    if (items[m].y > maxY)
                        items[m].y = maxY
                    if (m > 0) {
                        var maxPrev = items[m].y - gap - items[m - 1].h
                        if (items[m - 1].y > maxPrev)
                            items[m - 1].y = Math.max(top, maxPrev)
                    }
                    lastBottom = items[items.length - 1].y + items[items.length - 1].h
                }
            }
        }

        saveNormalizedPositions(items)
    }

    // Drop at the actual mouse position. The dragged card keeps that position
    // whenever it is free; if it intersects another card, move only the
    // dragged card to the nearest free gap.
    function dropPanelAtPosition(key, currentRootY) {
        if (draggingPanel !== key)
            return

        updatePanelDrag(key, currentRootY)

        var top = 54
        var bottomLimit = Math.max(top, root.height - bottomInset - 8)
        var h = panelHeight(key)
        var desired = Math.max(top, Math.min(bottomLimit - h, dragVisualY))
        var gap = 10
        var keys = ["Checklist", "Flight Conditions", "Alerting", "ATC"]
        var obstacles = []

        for (var i = 0; i < keys.length; ++i) {
            var other = keys[i]
            if (other !== key && panelVisible(other))
                obstacles.push({ key: other, y: panelPositionY(other), h: panelHeight(other) })
        }

        function overlaps(y, obstacle) {
            return y < obstacle.y + obstacle.h + gap &&
                   y + h + gap > obstacle.y
        }

        var candidates = [desired, top, bottomLimit - h]
        for (var j = 0; j < obstacles.length; ++j) {
            candidates.push(obstacles[j].y - gap - h)
            candidates.push(obstacles[j].y + obstacles[j].h + gap)
        }

        var best = desired
        var bestDistance = Number.POSITIVE_INFINITY
        for (var k = 0; k < candidates.length; ++k) {
            var candidate = Math.max(top, Math.min(bottomLimit - h, candidates[k]))
            var free = true
            for (var m = 0; m < obstacles.length; ++m) {
                if (overlaps(candidate, obstacles[m])) {
                    free = false
                    break
                }
            }
            if (free) {
                var distance = Math.abs(candidate - desired)
                if (distance < bestDistance) {
                    best = candidate
                    bestDistance = distance
                }
            }
        }

        panelPositions[key] = Math.round(best)
        savePanelPositions()
        draggingPanel = ""
        dragVisualY = 0
        dragGrabOffsetY = 0
    }

    function cancelPanelDrag(key) {
        if (draggingPanel !== key)
            return
        draggingPanel = ""
        dragVisualY = 0
        dragGrabOffsetY = 0
    }

    Component.onCompleted: {
        var migratedOrder = panelOrder.filter(function(key) {
            return key !== "Information"
        })
        var requiredOrder = ["Checklist", "Flight Conditions", "Alerting", "ATC"]
        for (var i = 0; i < requiredOrder.length; ++i) {
            if (migratedOrder.indexOf(requiredOrder[i]) < 0)
                migratedOrder.push(requiredOrder[i])
        }
        panelOrder = migratedOrder
        panelOrderSettings.orderCsv = migratedOrder.join(",")
        loadPanelPositions()
        Qt.callLater(root.reflowPanelPositions)
    }

    function panelVisible(key) {
        // Exclusive reading mode: show only the selected panel plus the fixed ATC area.
        // Stored panel positions are never modified; leaving detail mode restores them.
        if (root.selectedOperationalTool !== "") {
            if (key === "ATC") return root.atcHeaderVisible || root.atcVisibleButtonCount > 0
            if (root.selectedOperationalTool === "CHECKLIST") return key === "Checklist"
            if (root.selectedOperationalTool === "ALERTING") return key === "Alerting"
            if (root.selectedOperationalTool === "WEATHER" || root.selectedOperationalTool === "NOTAM")
                return key === "Flight Conditions"
            return false
        }
        if (key === "Information")
            return true
        if (key === "Checklist")
            return panelSettingsPopup.enabledTools.indexOf("Checklist") >= 0
        if (key === "Flight Conditions")
            return ((panelSettingsPopup.enabledTools.indexOf("Weather") >= 0
                     || root.weatherPilotAttentionRequired)
                    || (panelSettingsPopup.enabledTools.indexOf("NOTAM") >= 0
                        || root.notamPilotAttentionRequired))
        if (key === "Alerting")
            return panelSettingsPopup.enabledTools.indexOf("Information") >= 0
                   || root.hasUnacknowledgedCriticalMessage()
        if (key === "ATC")
            return root.atcHeaderVisible || root.atcVisibleButtonCount > 0
        return false
    }

    function panelHeight(key) {
        if (key === "Information")
            return informationTitleCard.height
        if (key === "Checklist")
            return checklistCard.height
        if (key === "Flight Conditions")
            return operationalCard.height
        if (key === "Alerting")
            return informationCard.height
        if (key === "ATC")
            return atcWorkArea.height
        return 0
    }

    function panelBaseY(key) {
        var y = 54
        for (var i = 0; i < panelOrder.length; ++i) {
            var current = panelOrder[i]
            if (current === key)
                return y
            if (panelVisible(current))
                y += panelHeight(current) + 10
        }
        return y
    }


    // Preview state only. Live weather/NOTAM providers must supply authoritative data.
    property string selectedOperationalTool: ""
    property string selectedNotamId: ""
    // NOTAMs already reviewed are removed from the active queue. The current
    // selection is promoted to the first position; remaining records keep source order.
    property var reviewedNotamIds: []

    function displayedNotamRecords() {
        var reviewed = root.reviewedNotamIds || []
        var records = (root.notamRecords || []).filter(function(record) {
            return reviewed.indexOf(String(record.id || "UNKNOWN")) < 0
        })
        var selectedIndex = -1
        for (var i = 0; i < records.length; ++i) {
            if (String(records[i].id || "UNKNOWN") === root.selectedNotamId) {
                selectedIndex = i
                break
            }
        }
        if (selectedIndex > 0)
            records.unshift(records.splice(selectedIndex, 1)[0])
        return records
    }

    function beginNotamReview() {
        root.reviewedNotamIds = []
        if (root.notamRecords.length > 0) {
            root.selectedNotamId = String(root.notamRecords[0].id || "UNKNOWN")
            root.notamSelectionRequested(root.selectedNotamId)
        }
        Qt.callLater(root.focusSelectedNotamAtTop)
    }

    function selectNextNotam(notamId) {
        var nextId = String(notamId || "UNKNOWN")
        var previousId = String(root.selectedNotamId || "")
        if (previousId && previousId !== nextId && (root.reviewedNotamIds || []).indexOf(previousId) < 0)
            root.reviewedNotamIds = root.reviewedNotamIds.concat([previousId])
        root.selectedNotamId = nextId
        root.notamSelectionRequested(nextId)
        Qt.callLater(root.focusSelectedNotamAtTop)
    }

    onNotamSnapshotIdChanged: {
        root.reviewedNotamIds = []
        root.selectedNotamId = ""
    }

    function focusSelectedNotamAtTop() {
        if (root.selectedOperationalTool === "NOTAM" && operationalDetails.visible)
            operationalDetails.contentY = 0
    }

    onNotamRecordsChanged: Qt.callLater(root.focusSelectedNotamAtTop)
    onSelectedNotamIdChanged: Qt.callLater(root.focusSelectedNotamAtTop)
    signal notamSelectionRequested(string notamId)
    property var notamRecords: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.notamRecords : []
    property string notamSnapshotId: (typeof faaNmsClient !== "undefined" && faaNmsClient !== null) ? faaNmsClient.notamSnapshotId : ""
    // Set only by the authoritative route-planning/revalidation result.
    // HMI must not infer pilot attention from weather/NOTAM presence alone.
    property bool weatherPilotAttentionRequired: false
    property var geometryUi: ({})
    signal geometryCommand(string command, var value)
    property bool compassWeatherActive: false
    property var pointService: null
    property var weatherCenter: null
    property string routeWindState: "NOT_REQUESTED"
    property string routeWindMessage: ""
    property var routeWindResult: ({})
    signal windProfileRequested()
    onSelectedOperationalToolChanged: operationalDetails.contentY = 0
    property bool notamPilotAttentionRequired: false
    readonly property bool geometryActionPending: (geometryUi.templates || []).length > 0 && geometryUi.complete !== true
    readonly property int checklistActionCount: visibleChecklistItems().length + Number(geometryUi.pendingActions || 0)
    readonly property bool checklistComplete: checklistActionCount === 0 && !geometryActionPending
    onChecklistCompleteChanged: {
        if (checklistComplete && selectedOperationalTool === "CHECKLIST")
            selectedOperationalTool = ""
    }
    readonly property bool mapAlertsEnabled:
        panelSettingsPopup.enabledTools.indexOf("Map Alerts") >= 0
    property var systemMessages: [
        { id: "SYS-C2-001", kind: "FAILURE", title: "Потеря связи C2", detail: "Связь с БПЛА требует проверки. Проверьте состояние канала и доступность аппарата.", action: "Проверить связь с БПЛА", requiresIntervention: true, severity: "critical" },
        { id: "SYS-WIND-001", kind: "WARNING", title: "Коррекция ветра требует подтверждения", detail: "Изменение ветровых условий повлияло на расчёт маршрута. Проверьте обновлённую коррекцию.", action: "Проверить коррекцию маршрута", requiresIntervention: true, severity: "warning", sourceTool: "WEATHER" },
        { id: "SYS-BAT-001", kind: "CHANGE", title: "Применена модель деградации батареи", detail: "Расчёт производительности учитывает деградацию аккумулятора.", action: "", requiresIntervention: false, severity: "info" }
    ]
    // null preserves the physical-workspace message source. V-FLT supplies
    // only live calculation conditions, never the physical demo fixtures.
    property var virtualSystemMessages: null
    readonly property var effectiveSystemMessages:
        virtualSystemMessages !== null ? virtualSystemMessages : systemMessages
    property var acknowledgedMessageIds: []
    property var selectedInformationMessage: null
    property bool interventionMode: false
    onVirtualSystemMessagesChanged: {
        if (!selectedInformationMessage) return
        if (virtualSystemMessages !== null || selectedInformationMessage.persistent) {
            var current = (virtualSystemMessages || []).filter(function(message) {
                return message.id === selectedInformationMessage.id
            })
            selectedInformationMessage = current.length ? current[0] : null
            interventionMode = false
        }
    }
    signal pilotInterventionRequested(string messageId)
    // SET is a manual mission setup action only; automatic-mode validation has its own flow.
    property bool validationVisible: manualCreationMode
    property real validationPulse: 1.0

    // ATC work area sizes itself to the currently enabled action buttons.
    property bool atcHeaderVisible: panelSettingsPopup.enabledTools.indexOf("Readiness") >= 0
    property bool atcValidationVisible: root.validationVisible && panelSettingsPopup.enabledTools.indexOf("Validation") >= 0
    property bool manualModelStatusVisible: root.atcValidationVisible && root.manualCreationMode
                                            && root.manualModelValidationStatus !== "NOT_CHECKED"
    property bool atcSendVisible: panelSettingsPopup.enabledTools.indexOf("Send Flight Plan") >= 0
    property bool atcStartVisible: panelSettingsPopup.enabledTools.indexOf("Start Mission") >= 0
    property int atcVisibleButtonCount: (atcValidationVisible ? 1 : 0)
                                        + (atcSendVisible ? 1 : 0)
                                        + (atcStartVisible ? 1 : 0)
    property int atcButtonHeight: 38
    property int atcButtonGap: 10
    property int atcButtonStackTop: atcHeaderVisible ? 43 : 12
    property int atcWorkAreaHeight: (atcHeaderVisible ? 33 : 12)
                                    + (atcHeaderVisible && atcVisibleButtonCount > 0 ? atcButtonGap : 0)
                                    + atcVisibleButtonCount * atcButtonHeight
                                    + Math.max(0, atcVisibleButtonCount - 1) * atcButtonGap
                                    + (root.manualModelStatusVisible ? 44 : 0)
                                    + 12
    property int atcValidationY: atcWorkArea.y + atcButtonStackTop
    property int atcSendY: atcValidationY + (atcValidationVisible ? atcButtonHeight + atcButtonGap : 0)
                            + (root.manualModelStatusVisible ? 44 : 0)
    property int atcStartY: atcValidationY
                            + (atcValidationVisible ? atcButtonHeight + atcButtonGap : 0)
                            + (root.manualModelStatusVisible ? 44 : 0)
                            + (atcSendVisible ? atcButtonHeight + atcButtonGap : 0)

    signal startMissionRequested()
    signal virtualPreviewRequested()
    signal setManualMissionRequested()

    Rectangle {
        anchors.fill: parent
        color: root.bg
    }

    // Consume wheel input within the panel so it cannot zoom the underlying map.
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) { event.accepted = true }
    }

    // Edge ownership mirrors LeftPanel. MainContent disables the top and bottom
    // edges so TopHeader and BottomToolbar each provide one continuous shared line.
    Rectangle {
        visible: root.showTopBorder
        x: 0
        y: 0
        width: parent.width
        height: 1
        color: root.cyan
        antialiasing: false
    }
    Rectangle {
        visible: root.showRightBorder
        x: parent.width - 1
        y: 0
        width: 1
        height: parent.height
        color: root.cyan
        antialiasing: false
    }
    Rectangle {
        visible: root.showBottomBorder
        x: 0
        y: parent.height - 1
        width: parent.width
        height: 1
        color: root.cyan
        antialiasing: false
    }
    Rectangle {
        visible: root.showLeftBorder
        x: 0
        y: 0
        width: 1
        height: parent.height
        color: root.cyan
        antialiasing: false
    }

    // INFORMATION is the fixed right-panel title, not a reorderable card.
    Rectangle {
        id: informationTitleCard
        visible: true
        x: 16
        y: 8
        width: parent.width - 32
        height: 38
        color: "transparent"

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: "INFORMATION"
            color: root.text
            font.family: "Roboto"
            font.pixelSize: 15
            font.bold: false
            elide: Text.ElideRight
        }
    }

    // Checklist card — same rounded, outlined visual language as ATC.
    Rectangle {
        id: checklistCard
        visible: root.panelVisible("Checklist")
        x: 16
        y: root.selectedOperationalTool === "CHECKLIST" ? informationTitleCard.y + informationTitleCard.height + 8 : (root.draggingPanel === "Checklist" ? root.dragVisualY : root.panelPositionY("Checklist"))
        width: parent.width - 32
        height: root.checklistComplete ? 34 : (root.selectedOperationalTool === "CHECKLIST" ? Math.max(34, atcWorkArea.y - informationTitleCard.y - informationTitleCard.height - 16) : Math.min(48 + checklistList.implicitHeight, Math.max(90, parent.height * 0.34)))
        clip: root.selectedOperationalTool !== ""
        radius: 8
        color: "transparent"
        border.color: "#236078"
        border.width: 1
        antialiasing: true
        z: root.draggingPanel === "Checklist" ? 200 : (root.selectedOperationalTool === "CHECKLIST" ? 300 : 1)
        onHeightChanged: Qt.callLater(root.reflowPanelPositions)
    }

    Rectangle {
        visible: checklistCard.visible
        x: checklistCard.x + 1
        y: checklistCard.y + 1
        width: checklistCard.width - 2
        height: 32
        radius: 7
        color: "#0B1B2B"
        antialiasing: true

        Rectangle {
            x: 0
            y: height / 2
            width: parent.width
            height: parent.height / 2
            color: parent.color
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: checklistCounts.left
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: root.checklistComplete ? "CHECKLIST OK" : "CHECKLIST"
            color: root.checklistComplete ? root.green : root.text
            font.family: "Roboto"
            font.pixelSize: 13
            font.bold: false
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        MouseArea {
            // The panel header is the drag handle. No visual grip is shown.
            anchors.fill: parent
            preventStealing: true
            onPressed: root.beginPanelDrag("Checklist", mapToItem(root, mouse.x, mouse.y).y)
            onPositionChanged: root.updatePanelDrag("Checklist", mapToItem(root, mouse.x, mouse.y).y)
            onReleased: {
                root.updatePanelDrag("Checklist", mapToItem(root, mouse.x, mouse.y).y)
                root.dropPanelAtPosition("Checklist", mapToItem(root, mouse.x, mouse.y).y)
            }
            onCanceled: root.cancelPanelDrag("Checklist")
            onClicked: {
                if (root.checklistComplete || root.selectedOperationalTool === "CHECKLIST") {
                    root.selectedOperationalTool = ""
                } else {
                    root.selectedOperationalTool = "CHECKLIST"
                }
            }
        }

        Row {
            id: checklistCounts
            visible: !root.checklistComplete && root.checklistActionCount > 0
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Text {
                text: String(root.checklistActionCount)
                color: root.checklistActionCount > 0 ? "#FF00D4" : (root.readinessStatus === "READY" ? root.green : root.secondary)
                font.family: "Roboto"
                font.pixelSize: 13
                font.bold: false
            }
            Text {
                text: "ACTIONS"
                color: root.checklistActionCount > 0 ? "#FF00D4" : (root.readinessStatus === "READY" ? root.green : root.secondary)
                font.family: "Roboto"
                font.pixelSize: 13
                font.bold: false
            }
        }
    }

    Flickable {
        id: checklistScroller
        x: checklistCard.x + 12
        y: checklistCard.y + 39
        width: checklistCard.width - 24
        height: Math.max(0, checklistCard.height - 48)
        contentWidth: width
        contentHeight: checklistList.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        visible: checklistCard.visible && !root.checklistComplete && (root.selectedOperationalTool === "" || root.selectedOperationalTool === "CHECKLIST")

        Column {
            id: checklistList
            width: checklistScroller.width
            spacing: 1
            Column {
                width: checklistList.width
                visible: (root.geometryUi.templates || []).length > 0
                spacing: 4

                Text {
                    width: checklistList.width
                    visible: root.geometryUi.settingOrigin === true || root.geometryUi.capturing === true
                    height: visible ? 24 : 0
                    text: root.geometryUi.settingOrigin ? "Установите точку взлёта" : "Определите рабочую область"
                    color: root.secondary
                    font.family: "Roboto"
                    font.pixelSize: 13
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                }
                Repeater {
                    model: [{key:"finish",label:"FINISH AREA"},{key:"clear",label:"CLEAR"}]
                    delegate: Rectangle {
                        required property var modelData
                        visible: root.geometryUi[modelData.key] === true
                        width: checklistList.width
                        height: visible ? 26 : 0
                        radius: 4; color: "#10263a"; border.color: "#214a68"
                        Text { anchors.centerIn: parent; text: parent.modelData.label; color: "#e5f0fa"; font.pixelSize: 11 }
                        MouseArea { anchors.fill: parent; onClicked: root.geometryCommand(parent.modelData.key, null) }
                    }
                }
                Row {
                    visible: root.geometryUi.agl === true
                    spacing: 5
                    Text { text: "TARGET AGL m"; color: root.secondary; font.pixelSize: 11 }
                    TextInput { width: 45; color: "#ffffff"; text: String(root.geometryUi.aglValue || 40); onEditingFinished: root.geometryCommand("agl", Number(text)) }
                }
            }
            Repeater {
                model: root.visibleChecklistItems()
                delegate: Text {
                    width: checklistList.width
                    height: 17
                    text: "○  " + modelData.label
                    color: root.secondary
                    font.family: "Roboto"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }

    // Weather and NOTAM are dedicated tools. Until connected, they explicitly
    // report missing data rather than implying a successful operational check.
    Rectangle {
        id: operationalCard
        visible: root.panelVisible("Flight Conditions")
        x: 16
        y: root.selectedOperationalTool !== "" ? informationTitleCard.y + informationTitleCard.height + 8 : (root.draggingPanel === "Flight Conditions" ? root.dragVisualY : root.panelPositionY("Flight Conditions"))
        width: parent.width - 32
        height: root.selectedOperationalTool !== "" ? Math.max(34, atcWorkArea.y - informationTitleCard.y - informationTitleCard.height - 16) : 94
        radius: 8
        color: root.selectedOperationalTool !== "" ? root.bg : "transparent"
        // Hide the shared Flight Conditions frame while NOTAM is expanded.
        // Individual NOTAM cards retain their own borders.
        border.color: "#236078"
        border.width: root.selectedOperationalTool === "NOTAM" ? 0 : 1
        antialiasing: true
        clip: root.selectedOperationalTool !== ""
        z: root.draggingPanel === "Flight Conditions" ? 200 : (root.selectedOperationalTool !== "" ? 300 : 1)
        onHeightChanged: Qt.callLater(root.reflowPanelPositions)

        Rectangle {
            x: 1; y: 1; width: parent.width - 2; height: 32
            radius: 7; color: "#0B1B2B"
            Rectangle { x: 0; y: height / 2; width: parent.width; height: parent.height / 2; color: parent.color }
            Text {
                anchors.left: parent.left; anchors.leftMargin: 12
                anchors.right: parent.right; anchors.rightMargin: 32
                anchors.verticalCenter: parent.verticalCenter
                text: "FLIGHT CONDITIONS"
                color: root.text; font.family: "Roboto"; font.pixelSize: 12; font.bold: false
            }
        MouseArea {
            // The panel header is the drag handle. No visual grip is shown.
            anchors.fill: parent
            preventStealing: true
            onPressed: root.beginPanelDrag("Flight Conditions", mapToItem(root, mouse.x, mouse.y).y)
            onPositionChanged: root.updatePanelDrag("Flight Conditions", mapToItem(root, mouse.x, mouse.y).y)
            onReleased: {
                root.updatePanelDrag("Flight Conditions", mapToItem(root, mouse.x, mouse.y).y)
                root.dropPanelAtPosition("Flight Conditions", mapToItem(root, mouse.x, mouse.y).y)
            }
            onCanceled: root.cancelPanelDrag("Flight Conditions")
            onClicked: {
                if (root.selectedOperationalTool === "WEATHER" || root.selectedOperationalTool === "NOTAM")
                    root.selectedOperationalTool = ""
            }
        }
        }

        Column {
            x: 8; y: 38; width: parent.width - 16; spacing: 3
            visible: root.selectedOperationalTool === "" || root.selectedOperationalTool === "CHECKLIST"

            Item {
                visible: panelSettingsPopup.enabledTools.indexOf("Weather") >= 0
                         || root.weatherPilotAttentionRequired
                width: parent.width; height: 23
                Row {
                    anchors.fill: parent
                    spacing: 8
                    Text { id: weatherStatusLabel; width: parent.width * 0.42; text: "WEATHER"; color: weatherPoint.ready ? root.green : root.amber; font.family: "Roboto"; font.pixelSize: 11; verticalAlignment: Text.AlignVCenter }
                    Text { width: parent.width - weatherStatusLabel.width - parent.spacing; text: weatherPoint.summary; color: weatherPoint.ready ? root.cyan : root.amber; elide: Text.ElideRight; font.family: "Roboto"; font.pixelSize: 10; font.bold: false; horizontalAlignment: Text.AlignRight; verticalAlignment: Text.AlignVCenter }
                }
                MouseArea { anchors.fill: parent; z: 1; cursorShape: Qt.PointingHandCursor; onClicked: root.selectedOperationalTool = "WEATHER" }
            }
            Row {
                visible: panelSettingsPopup.enabledTools.indexOf("NOTAM") >= 0
                         || root.notamPilotAttentionRequired
                width: parent.width; height: 23
                spacing: 4
                Item {
                    id: notamTextArea
                    width: parent.width
                    height: parent.height
                    Text {
                        id: notamStatusLabel
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: 48
                        text: "NOTAM"
                        color: root.notamRecords.length > 0 ? "#64FF00" : root.amber
                        font.family: "Roboto"
                        font.pixelSize: 11
                        verticalAlignment: Text.AlignVCenter
                    }
                    Text {
                        id: notamRecordCount
                        anchors.left: notamStatusLabel.right
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.notamRecords.length > 0
                        text: String(root.notamRecords.length)
                        color: root.cyan
                        font.family: "Roboto"
                        font.pixelSize: 9
                        font.bold: false
                        horizontalAlignment: Text.AlignRight
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    MouseArea {
                        anchors.fill: parent
                        z: -1
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.selectedOperationalTool = "NOTAM"
                            root.beginNotamReview()
                        }
                    }
                }
            }
        }

        Flickable {
            id: operationalDetails
            x: 10; y: 39; width: parent.width - 20; height: Math.max(0, parent.height - 45)
            contentWidth: width; contentHeight: operationalDetailColumn.implicitHeight
            clip: true; boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            visible: (root.selectedOperationalTool === "WEATHER"
                       && (panelSettingsPopup.enabledTools.indexOf("Weather") >= 0 || root.weatherPilotAttentionRequired))
                     || (root.selectedOperationalTool === "NOTAM"
                         && (panelSettingsPopup.enabledTools.indexOf("NOTAM") >= 0 || root.notamPilotAttentionRequired))
            Column {
                id: operationalDetailColumn
                width: operationalDetails.width
                spacing: 4
                Column {
                    width: parent.width
                    visible: root.selectedOperationalTool === "WEATHER"
                    spacing: 10
                    PointWeatherCard {
                        id: weatherPoint
                        width: parent.width
                        service: root.pointService
                        mapModeAvailable: true
                        mapCenter: root.weatherCenter
                        monitorEnabled: root.compassWeatherActive || (root.visible && (root.selectedOperationalTool === "" || root.selectedOperationalTool === "WEATHER")
                                        && (panelSettingsPopup.enabledTools.indexOf("Weather") >= 0 || root.weatherPilotAttentionRequired))
                    }
                    Rectangle { width: parent.width; height: 1; color: "#2B4055" }
                    Text {
                        text: "ВЕТЕР ПО МАРШРУТУ · GFS"
                        color: root.cyan; font.family: "Roboto"; font.bold: false; font.pixelSize: 11
                    }
                    Text {
                        width: parent.width
                        text: root.routeWindState === "NOT_REQUESTED"
                            ? "Задайте время вылета UTC и буфер в профиле проверенного маршрута."
                            : root.routeWindMessage
                        textFormat: Text.PlainText; wrapMode: Text.Wrap
                        color: root.routeWindState === "WEATHER_ASSESSMENT_READY" ? root.text : root.amber
                        font.family: "Roboto"; font.pixelSize: 11
                    }
                    Text {
                        width: parent.width
                        visible: root.routeWindState === "WEATHER_ASSESSMENT_READY"
                        text: visible ? "Выпуск NOAA " + String(root.routeWindResult.modelRunUtc || "—")
                            + "\nСнимок " + String(root.routeWindResult.weatherSnapshotId || "—") : ""
                        textFormat: Text.PlainText; wrapMode: Text.WrapAnywhere
                        color: root.secondary; font.family: "Roboto"; font.pixelSize: 10
                    }
                    Rectangle {
                        width: parent.width; height: 30; radius: 4; color: "#112A3B"; border.color: "#315770"
                        Text { anchors.centerIn: parent; text: "Открыть профиль маршрута"; color: root.cyan; font.pixelSize: 11 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.windProfileRequested() }
                    }
                    Text {
                        width: parent.width; wrapMode: Text.WordWrap; color: root.secondary
                        font.family: "Roboto"; font.pixelSize: 10
                        text: "Прогноз ветра не подтверждает готовность к полёту."
                    }
                }
                Text {
                    width: parent.width
                    visible: root.selectedOperationalTool === "NOTAM"
                    text: root.notamRecords.length > 0 ? "Ограничений загружено: " + root.notamRecords.length + ". Маршрут ещё не проверен." : "Ограничения не загружены. Это не подтверждает отсутствие запретов."
                    color: root.text; font.family: "Roboto"; font.pixelSize: 11; wrapMode: Text.WordWrap
                }
                Repeater {
                    id: notamRepeater
                    model: root.selectedOperationalTool === "NOTAM" ? root.displayedNotamRecords() : []
                    delegate: Rectangle {
                        required property var modelData
                        width: operationalDetailColumn.width
                        height: recordColumn.implicitHeight + 12
                        color: String(modelData.id || "UNKNOWN") === root.selectedNotamId ? "#18354A" : "#071321"
                        border.color: String(modelData.id || "UNKNOWN") === root.selectedNotamId ? root.cyan : "#31465B"
                        border.width: 1
                        radius: 3
                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.selectNextNotam(modelData.id)
                        }
                        Column {
                            id: recordColumn
                            x: 6; y: 6; width: parent.width - 12; spacing: 3
                            Text { width: parent.width; text: String(modelData.number || modelData.id || "NOTAM"); color: root.amber; font.family: "Roboto"; font.pixelSize: 10; font.bold: false; wrapMode: Text.WrapAnywhere }
                            Text { width: parent.width; text: "Высота: " + String(modelData.lowerLimitRaw || "не указана") + " — " + String(modelData.upperLimitRaw || "не указана"); color: root.text; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.WordWrap }
                            Text { width: parent.width; text: "Действует: " + String(modelData.effectiveStart || "время не указано") + " — " + String(modelData.effectiveEnd || "время не указано"); color: root.secondary; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.WordWrap }
                            TextEdit {
                                id: notamSelectableText
                                width: parent.width
                                height: String(modelData.id || "UNKNOWN") === root.selectedNotamId
                                        ? contentHeight : Math.min(contentHeight, 72)
                                clip: true
                                readOnly: true
                                selectByMouse: true
                                activeFocusOnPress: true
                                persistentSelection: true
                                textFormat: TextEdit.PlainText
                                text: String(modelData.originalText || modelData.text || "Текст NOTAM недоступен")
                                color: root.text
                                selectionColor: "#236078"
                                selectedTextColor: "#FFFFFF"
                                font.family: "Roboto"
                                font.pixelSize: 10
                                wrapMode: TextEdit.Wrap
                            }
                            Text {
                                width: parent.width
                                visible: notamSelectableText.selectedText.length > 0
                                height: visible ? implicitHeight : 0
                                text: "Копировать выделенное"
                                color: root.cyan
                                font.family: "Roboto"
                                font.pixelSize: 10
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: notamSelectableText.copy()
                                }
                            }
                        }
                    }
                }
                Text {
                    text: "‹ НАЗАД"
                    color: root.cyan; font.family: "Roboto"; font.pixelSize: 10
                    MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.selectedOperationalTool = "" }
                }
            }
        }
    }

    function openSystemMessage(message) {
        selectedInformationMessage = message
        interventionMode = false
    }

    // INFORMATION: acknowledgement hides an item from this overview only.
    // Source events remain in the system journal/audit trail.
    function visibleSystemMessages() {
        return effectiveSystemMessages.filter(function(message) {
            var sourceRequiresAttention =
                    message.sourceTool === "WEATHER" ? root.weatherPilotAttentionRequired :
                    message.sourceTool === "NOTAM" ? root.notamPilotAttentionRequired : true
            return (message.persistent || acknowledgedMessageIds.indexOf(message.id) < 0) &&
                   sourceRequiresAttention &&
                   (message.requiresIntervention || message.severity === "critical" || message.severity === "warning")
        })
    }

    function visibleChecklistItems() {
        return pilotActions
    }

    function hasUnacknowledgedCriticalMessage() {
        return effectiveSystemMessages.some(function(message) {
            return message.severity === "critical" &&
                   (message.persistent || acknowledgedMessageIds.indexOf(message.id) < 0)
        })
    }

    function acknowledgeInformationMessage() {
        if (!selectedInformationMessage)
            return
        if (!selectedInformationMessage.persistent) {
            var next = acknowledgedMessageIds.slice()
            if (next.indexOf(selectedInformationMessage.id) < 0)
                next.push(selectedInformationMessage.id)
            acknowledgedMessageIds = next
        }
        selectedInformationMessage = null
        interventionMode = false
    }

    // The message card grows with its content and remains bounded by the right panel.
    // ATC is an independently reorderable panel and is no longer a fixed bottom anchor.
    readonly property real informationAvailableHeight:
        Math.max(72, parent.height - informationCard.y - 20)

    Rectangle {
        id: informationCard
        visible: root.panelVisible("Alerting")
        x: 16
        y: root.selectedOperationalTool === "ALERTING" ? informationTitleCard.y + informationTitleCard.height + 8 : (root.draggingPanel === "Alerting" ? root.dragVisualY : root.panelPositionY("Alerting"))
        width: parent.width - 32
        height: root.selectedOperationalTool === "ALERTING" ? Math.max(34, atcWorkArea.y - informationTitleCard.y - informationTitleCard.height - 16) : Math.max(72, Math.min(root.informationAvailableHeight, (root.selectedInformationMessage ? informationDetailsColumn.implicitHeight : informationList.implicitHeight) + 48))
        clip: root.selectedOperationalTool !== ""
        radius: 8
        color: "transparent"
        border.color: "#236078"
        border.width: 1
        antialiasing: true
        z: root.draggingPanel === "Alerting" ? 200 : (root.selectedOperationalTool === "ALERTING" ? 300 : 1)
        onHeightChanged: Qt.callLater(root.reflowPanelPositions)
    }

    Rectangle {
        visible: informationCard.visible
        x: informationCard.x + 1
        y: informationCard.y + 1
        width: informationCard.width - 2
        height: 32
        radius: 7
        color: "#0B1B2B"
        antialiasing: true

        Rectangle {
            x: 0
            y: height / 2
            width: parent.width
            height: parent.height / 2
            color: parent.color
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 32
            anchors.verticalCenter: parent.verticalCenter
            text: "ALERTING"
            color: root.text
            font.family: "Roboto"
            font.pixelSize: 13
            font.bold: false
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        MouseArea {
            // The panel header is the drag handle. No visual grip is shown.
            anchors.fill: parent
            preventStealing: true
            onPressed: root.beginPanelDrag("Alerting", mapToItem(root, mouse.x, mouse.y).y)
            onPositionChanged: root.updatePanelDrag("Alerting", mapToItem(root, mouse.x, mouse.y).y)
            onReleased: {
                root.updatePanelDrag("Alerting", mapToItem(root, mouse.x, mouse.y).y)
                root.dropPanelAtPosition("Alerting", mapToItem(root, mouse.x, mouse.y).y)
            }
            onCanceled: root.cancelPanelDrag("Alerting")
            onClicked: {
                if (root.selectedOperationalTool === "ALERTING") {
                    root.selectedOperationalTool = ""
                } else {
                    root.selectedInformationMessage = null
                    root.interventionMode = false
                    root.selectedOperationalTool = "ALERTING"
                }
            }
        }
    }

    // Empty body is intentional: no unacknowledged messages means no alert text.
    Flickable {
        id: informationOverview
        visible: informationCard.visible && !root.selectedInformationMessage
        x: informationCard.x + 10
        y: informationCard.y + 39
        width: informationCard.width - 20
        height: Math.max(0, informationCard.height - 48)
        contentWidth: width
        contentHeight: informationList.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
            id: informationList
            width: informationOverview.width
            spacing: 2

        Repeater {
            model: root.visibleSystemMessages()

            delegate: Item {
                width: informationList.width
                // Card height follows the wrapped message text, not a fixed row size.
                height: Math.max(39, messageBody.implicitHeight + 22)

                Rectangle {
                    anchors.fill: parent
                    radius: 4
                    color: messageMouse.containsMouse ? "#102337" : "#000000"
                    border.width: modelData.severity === "critical" ? 1 : 0
                    border.color: root.red
                }

                Text {
                    x: 4
                    y: 2
                    width: parent.width - 8
                    height: 15
                    text: (modelData.kind === "FAILURE" ? "✕  " :
                           modelData.kind === "WARNING" ? "⚠  " : "•  ") + modelData.kind
                    color: modelData.severity === "critical" ? root.red :
                           modelData.severity === "warning" ? root.amber : root.cyan
                    font.family: "Roboto"
                    font.pixelSize: 9
                    font.bold: false
                }

                Text {
                    id: messageBody
                    x: 4
                    y: 17
                    width: parent.width - 8
                    text: modelData.title
                    color: root.text
                    font.family: "Roboto"
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignLeft
                }

                MouseArea {
                    id: messageMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selectedInformationMessage = modelData
                        root.interventionMode = false
                    }
                }
            }
            }
        }
    }

    Flickable {
        id: informationDetails
        visible: informationCard.visible && !!root.selectedInformationMessage
        x: informationCard.x + 12
        y: informationCard.y + 40
        width: informationCard.width - 24
        height: Math.max(0, informationCard.height - 48)
        contentWidth: width
        contentHeight: informationDetailsColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        Column {
            id: informationDetailsColumn
            width: informationDetails.width
            spacing: 5

        Text {
            width: parent.width
            visible: root.selectedOperationalTool === "ALERTING"
            text: "‹ НАЗАД К СООБЩЕНИЯМ"
            color: root.cyan
            font.family: "Roboto"
            font.pixelSize: 11
            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.selectedInformationMessage = null
                    root.interventionMode = false
                }
            }
        }

        Text {
            width: parent.width
            text: root.selectedInformationMessage ? root.selectedInformationMessage.title : ""
            color: root.text
            font.family: "Roboto"
            font.pixelSize: 13
            font.bold: false
            wrapMode: Text.Wrap
        }

        Text {
            width: parent.width
            text: root.interventionMode && root.selectedInformationMessage
                  ? "ТРЕБУЕТСЯ ДЕЙСТВИЕ ПИЛОТА"
                  : (root.selectedInformationMessage ? root.selectedInformationMessage.detail : "")
            color: root.text
            font.family: "Roboto"
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }

        Text {
            visible: !!root.selectedInformationMessage && root.selectedInformationMessage.requiresIntervention
            width: parent.width
            text: root.interventionMode && root.selectedInformationMessage
                  ? root.selectedInformationMessage.action
                  : "Нажмите, чтобы открыть область действий пилота."
            color: root.cyan
            font.family: "Roboto"
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }

        Row {
            width: parent.width
            spacing: 6

            Rectangle {
                visible: !!root.selectedInformationMessage &&
                         root.selectedInformationMessage.requiresIntervention &&
                         !root.interventionMode
                width: (parent.width - parent.spacing) * 0.58
                height: 26
                radius: 3
                color: "#0B1B2B"
                border.color: root.cyan

                Text {
                    anchors.fill: parent
                    text: "К ДЕЙСТВИЮ"
                    color: root.cyan
                    font.family: "Roboto"
                    font.pixelSize: 8
                    font.bold: false
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        root.interventionMode = true
                        root.pilotInterventionRequested(root.selectedInformationMessage.id)
                    }
                }
            }

            Rectangle {
                width: root.selectedInformationMessage &&
                       root.selectedInformationMessage.requiresIntervention &&
                       !root.interventionMode
                       ? (parent.width - parent.spacing) * 0.42 : parent.width
                height: 26
                radius: 3
                color: "transparent"
                border.color: root.divider

                Text {
                    anchors.fill: parent
                    text: root.selectedInformationMessage &&
                          (root.selectedInformationMessage.persistent ||
                           (root.selectedInformationMessage.requiresIntervention && !root.interventionMode))
                          ? "НАЗАД" : "ПОДТВЕРДИТЬ"
                    color: root.secondary
                    font.family: "Roboto"
                    font.pixelSize: 8
                    font.bold: false
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (root.selectedInformationMessage &&
                            root.selectedInformationMessage.requiresIntervention &&
                            !root.interventionMode) {
                            root.selectedInformationMessage = null
                        } else {
                            root.acknowledgeInformationMessage()
                        }
                    }
                }
            }
            }
        }
    }

    // Unified ATC work area. The rounded frame encloses the heading and
    // all action controls, with a clear inset around every button.
    Rectangle {
        id: atcWorkArea
        visible: root.atcHeaderVisible || root.atcVisibleButtonCount > 0
        x: 16
        // Give the weather detail its full scroll area even with an old saved ATC position.
        y: root.selectedOperationalTool === "WEATHER" ? Math.max(54, root.height - root.bottomInset - height - 8)
            : root.draggingPanel === "ATC" ? root.dragVisualY : root.panelPositionY("ATC")
        width: parent.width - 32
        height: root.atcWorkAreaHeight
        clip: false
        radius: 8
        color: "transparent"
        border.color: "#236078"
        border.width: 1
        antialiasing: true
        z: root.draggingPanel === "ATC" ? 200 : 1
        onHeightChanged: Qt.callLater(root.reflowPanelPositions)
    }

    // Header is a filled band, not a separate bordered card.
    Rectangle {
        visible: root.atcHeaderVisible
        x: atcWorkArea.x + 1
        y: atcWorkArea.y + 1
        width: atcWorkArea.width - 2
        height: 32
        radius: 7
        color: "#0B1B2B"
        antialiasing: true

        // Square the lower corners of the header band so it joins the work area.
        Rectangle {
            x: 0
            y: height / 2
            width: parent.width
            height: parent.height / 2
            color: parent.color
        }

        Text {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 32
            anchors.verticalCenter: parent.verticalCenter
            text: "ATC"
            color: root.text
            font.family: "Roboto"
            font.pixelSize: 13
            font.bold: false
            verticalAlignment: Text.AlignVCenter
        }
        MouseArea {
            // The panel header is the drag handle. No visual grip is shown.
            anchors.fill: parent
            preventStealing: true
            onPressed: root.beginPanelDrag("ATC", mapToItem(root, mouse.x, mouse.y).y)
            onPositionChanged: root.updatePanelDrag("ATC", mapToItem(root, mouse.x, mouse.y).y)
            onReleased: {
                root.updatePanelDrag("ATC", mapToItem(root, mouse.x, mouse.y).y)
                root.dropPanelAtPosition("ATC", mapToItem(root, mouse.x, mouse.y).y)
            }
            onCanceled: root.cancelPanelDrag("ATC")
        }
    }

    Rectangle {
        visible: root.atcValidationVisible
        x: 26
        y: root.atcValidationY
        width: parent.width - 52
        height: root.atcButtonHeight
        color: root.manualValidationSucceeded ? root.green : validationMouse.enabled && validationMouse.containsMouse ? "#183243" : "transparent"
        border.color: validationMouse.pressed ? "#32FFFF" : root.green
        opacity: root.manualCreationMode && !root.manualCompositionComplete ? 0.55 : 1.0
        border.width: 1
    }

    Text {
        visible: root.atcValidationVisible
        x: 26
        y: root.atcValidationY
        width: parent.width - 52
        height: root.atcButtonHeight
        text: root.manualValidationSucceeded ? "SET ✓"
              : root.manualValidationStarted ? "CHECKING..."
              : root.manualSetBlocked ? "SET · ПОВТОРИТЬ" : "SET"
        opacity: root.manualCreationMode && !root.manualCompositionComplete ? 0.65 : 1.0
        color: root.manualValidationSucceeded ? root.bg : (root.manualSetBlocked ? root.amber : root.green)
        font.family: "Roboto"
        font.pixelSize: 12
        font.bold: false
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        id: validationMouse
        hoverEnabled: true
        visible: root.manualCreationMode && !root.manualValidationStarted && !root.manualValidationSucceeded
                 && panelSettingsPopup.enabledTools.indexOf("Validation") >= 0
        x: 26
        y: root.atcValidationY
        width: parent.width - 52
        height: root.atcButtonHeight
        enabled: root.manualCompositionComplete
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.setManualMissionRequested()
    }

    Text {
        visible: root.manualModelStatusVisible
        x: 26
        y: root.atcValidationY + root.atcButtonHeight + 5
        width: parent.width - 52
        height: 38
        text: root.manualModelValidationStatus === "MODEL_STRUCTURALLY_VALID_ROUTE_GENERATION_NOT_CONNECTED"
              ? "STRUCTURE OK · ROUTE GENERATION NOT CONNECTED"
              : root.manualModelValidationStatus.includes("MT01_REQUIRES_EXACTLY_ONE_ASSIGNED_VEHICLE")
                && root.manualModelValidationStatus.includes("MT01_CAMERA_EQUIPMENT_ASSIGNMENT_REQUIRED")
              ? "MT-01 · Для расчёта нужны назначенный БПЛА и проверенная камера."
              : root.manualModelValidationStatus
        maximumLineCount: 3
        elide: Text.ElideRight
        ToolTip.visible: modelStatusHover.hovered
        ToolTip.text: root.manualModelValidationStatus
        HoverHandler { id: modelStatusHover }
        color: root.amber
        font.family: "Roboto"
        font.pixelSize: 10
        wrapMode: Text.Wrap
        verticalAlignment: Text.AlignVCenter
    }

    SequentialAnimation on validationPulse {
        running: root.manualCreationMode && !root.manualValidationStarted && !root.manualValidationSucceeded
        loops: Animation.Infinite
        NumberAnimation { from: 0.35; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1.0; to: 0.35; duration: 650; easing.type: Easing.InOutSine }
    }

    Rectangle {
        visible: root.atcSendVisible
        x: 26
        y: root.atcSendY
        width: parent.width - 52
        height: root.atcButtonHeight
        color: "transparent"
        border.color: root.divider
        border.width: 1
    }

    Text {
        visible: root.atcSendVisible
        x: 26
        y: root.atcSendY
        width: parent.width - 52
        height: root.atcButtonHeight
        text: "SEND FLIGHT PLAN"
        color: root.secondary
        font.family: "Roboto"
        font.pixelSize: 12
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    Rectangle {
        visible: root.atcStartVisible
        x: 26
        y: root.atcStartY
        width: parent.width - 52
        height: root.atcButtonHeight
        color: startMouse.enabled && startMouse.containsMouse ? "#183243" : root.startControlEnabled ? "#10301F" : "#050505"
        border.color: startMouse.pressed ? "#32FFFF" : root.startControlEnabled ? root.green : root.divider
        border.width: 1
    }

    Text {
        visible: root.atcStartVisible
        x: 26
        y: root.atcStartY
        width: parent.width - 52
        height: root.atcButtonHeight
        text: root.virtualPreviewMode ? (root.virtualPreviewRunning ? "STOP PREVIEW" : "START MISSION\n" + (root.virtualPreviewAvailable ? "VISUAL PREVIEW" : root.virtualPreviewReason)) : "START MISSION"
        color: root.startControlEnabled ? root.green : root.muted
        font.family: "Roboto"
        font.pixelSize: root.virtualPreviewMode ? 10 : 12
        elide: Text.ElideRight
        wrapMode: Text.NoWrap
        font.bold: false
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    MouseArea {
        id: startMouse
        hoverEnabled: true
        visible: root.atcStartVisible
        x: 26
        y: root.atcStartY
        width: parent.width - 52
        height: root.atcButtonHeight
        enabled: root.startControlEnabled
        onClicked: {
            if (root.virtualPreviewMode)
                root.virtualPreviewRequested()
            else if (root.missionReleased)
                root.startMissionRequested()
        }
    }

    PanelSettingsButton {
        id: panelSettings
        active: panelSettingsPopup.open
        anchors.verticalCenter: informationTitleCard.verticalCenter
        anchors.right: informationTitleCard.right
        anchors.rightMargin: 0
        z: 400
        onClicked: panelSettingsPopup.open = !panelSettingsPopup.open
    }

    PanelSettingsPopup {
        id: panelSettingsPopup
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 44
        anchors.rightMargin: 10
        width: Math.max(0, Math.min(parent.width - 20, panelSettingsPopup.contentWidth))
        height: Math.max(0, Math.min(parent.height - 54, panelSettingsPopup.contentHeight))
        title: "PANEL CONTROL"
        fixedSections: root.fixedSections
        onFixedSectionsRequested: function(fixed) {
            panelOrderSettings.fixedSections = fixed
            panelOrderSettings.sync()
            root.fixedSections = fixed
            root.fixedVisualPositions = ({})
            Qt.callLater(root.reflowPanelPositions)
        }
        tools: ["Checklist", "Weather", "NOTAM", "Information", "Readiness", "Validation", "Send Flight Plan", "Start Mission", "Map Alerts"]
        toolGroups: [
            { key: "monitoring", title: "MONITORING", expandedByDefault: true, tools: ["Checklist", "Weather", "NOTAM", "Information"] },
            { key: "mission", title: "MISSION CONTROL", expandedByDefault: true, tools: ["Readiness", "Validation", "Send Flight Plan", "Start Mission"] },
            { key: "map", title: "MAP", expandedByDefault: false, tools: ["Map Alerts"] }
        ]
        onClosed: open = false
    }
}
