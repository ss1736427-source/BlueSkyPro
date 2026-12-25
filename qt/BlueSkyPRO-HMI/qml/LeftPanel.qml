import QtQuick

Item {
    id: root

    TextMetrics {
        id: widestTemplateText
        font.family: "Roboto"
        font.pixelSize: 15
        font.bold: false
        text: "Обнаружение и наблюдение за БПЛА (C-UAS)"
    }

    TextMetrics {
        id: headerTitleText
        font.family: "Roboto"
        font.pixelSize: 13
        font.bold: false
        text: "Миссии • TEST"
    }

    // Keep the established compact panel width; long template names are elided.
    implicitWidth: 270
    implicitHeight: 520
    // When hosted by MainContent the panel height is supplied by top/bottom anchors,
    // so it follows the workspace height automatically.

    property color bg: "#08111D"
    property color card: "#0C1725"
    property color selectedSurface: "#111F30"
    property color text: "#FFFFFF"
    property color secondary: "#BFBFBF"
    property color muted: "#7F7F7F"
    property color cyan: "#32FFFF"
    property color divider: "#7F7F7F"

    property bool showTopBorder: true
    property bool showRightBorder: true
    property bool showBottomBorder: true
    property bool showLeftBorder: true

    property bool missionVisible: true
    property bool missionCreationMode: false
    readonly property string newMissionType: "M"
    property string missionId: "BS-260920-A-001"
    // Automatic missions use the A-### identifier segment.
    readonly property bool missionIsAutomatic: missionId.indexOf("-A-") >= 0
    property color automaticMissionAccent: "#64FF00"
    property color missionReworkAccent: "#FF00FF"
    // Set to VERIFIED only after mission assembly and checks pass; otherwise REWORK.
    property string missionReviewState: "REWORK"
    readonly property color missionIdStatusColor: missionReviewState === "VERIFIED"
        ? automaticMissionAccent
        : missionReviewState === "REWORK" ? missionReworkAccent : text
    property string missionSummary: "3D картография территории"
    property bool missionIdExpanded: false
    readonly property string missionShortId: {
        var parts = missionId.split("-")
        return parts.length >= 4 ? parts[2] + "-" + parts[3] : missionId
    }
    property bool templatesExpanded: true
    property bool panelConfigOpen: false
    property int selectedTemplate: 1
    // Indices assigned to the current automatic mission; manual mode starts with no template selected.
    property var missionTemplateIndices: [1]
    property var manualTemplateSelection: []

    onMissionCreationModeChanged: {
        if (missionCreationMode)
            manualTemplateSelection = []
    }

    // Automatic mission: show only templates used to assemble this mission.
    // Manual creation: keep the full approved catalogue available.
    function templateIsVisible(index) {
        if (missionIsAutomatic && !missionCreationMode)
            return missionTemplateIndices.indexOf(index) >= 0
        return true
    }

    function templateIsSelected(index) {
        return missionCreationMode
            ? manualTemplateSelection.indexOf(index) >= 0
            : missionTemplateIndices.indexOf(index) >= 0
    }

    function toggleManualTemplate(index) {
        var next = manualTemplateSelection.slice()
        var position = next.indexOf(index)
        if (position >= 0)
            next.splice(position, 1)
        else {
            var exclusive = index <= 1 ? [0,1] : [2,3,4,5,6,7,12].indexOf(index) >= 0 ? [2,3,4,5,6,7,12] : []
            next = next.filter(function(i) { return exclusive.indexOf(i) < 0 })
            next.push(index)
        }
        manualTemplateSelection = next
        selectedTemplate = index
        templateSelected(index)
        manualTemplateSelectionCommitted(manualTemplateSelection)
    }
    property bool flyoutOpen: false
    property Item flyoutOwner: null
    property var flyoutIndices: []
    function templateLabel(i) {
        return i === 0 ? "2D картографирование" : i === 1 ? "3D картографирование" : templateModel.get(i).shortTitle
    }
    function chooseTemplate(i) {
        if (root.missionCreationMode) root.toggleManualTemplate(i)
        else if (root.templateIsSelected(i)) {
            root.selectedTemplate = i
            root.templateSelected(i)
        }
    }
    onPanelConfigOpenChanged: if (panelConfigOpen) flyoutOpen = false
    onTemplatesExpandedChanged: if (!templatesExpanded) flyoutOpen = false
    onVisibleChanged: if (!visible) flyoutOpen = false
    property bool analysisVisible: true
    property bool missionProfileActive: false

    signal hideMissionRequested()
    signal restoreMissionRequested()
    signal missionTemplateMenuRequested()
    signal missionProfileRequested()
    signal templateSelected(int index)
    signal manualTemplateSelectionCommitted(var indices)
    signal createMissionRequested()
    signal returnToAutoRequested()
    signal taskCreationRequested()
    signal panelConfigurationChanged()
    signal missionHidden()

    // Approved baseline: 13 mission templates (2026-10-01).
    ListModel {
        id: templateModel
        ListElement { title: "Картографирование территории"; shortTitle: "Картографирование"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "3D-картография и реконструкция"; shortTitle: "3D-картография"; subtitle: ""; accent: "#32FFFF" }
        ListElement { title: "Инспекция объектов и инфраструктуры"; shortTitle: "Инспекция объектов"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Мониторинг строительства"; shortTitle: "Мониторинг стройки"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Мониторинг территории и периметра"; shortTitle: "Мониторинг территории"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Поиск и спасение"; shortTitle: "Поиск и спасение"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Пожарный мониторинг и ЧС"; shortTitle: "Пожары и ЧС"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Экологический и природный мониторинг"; shortTitle: "Экомониторинг"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Сельское хозяйство"; shortTitle: "Сельское хозяйство"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Доставка грузов"; shortTitle: "Доставка грузов"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Ретрансляция связи"; shortTitle: "Ретрансляция связи"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Аэрофотосъёмка и медиапроизводство"; shortTitle: "Аэросъёмка и медиа"; subtitle: ""; accent: "#BFBFBF" }
        ListElement { title: "Обнаружение и наблюдение за БПЛА (C-UAS)"; shortTitle: "Обнаружение БПЛА"; subtitle: ""; accent: "#BFBFBF" }
    }
    Rectangle {
        anchors.fill: parent
        color: root.bg
    }

    // Consume wheel input within the panel so it cannot zoom the underlying map.
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: function(event) { event.accepted = true }
    }

    // Edge ownership is configurable. When a neighboring component already
    // draws a shared separator, disable this edge to prevent a doubled stroke.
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

    // Panel title bar: distinct hierarchy within the panel, using the
    // controlled selected surface and one cyan outline.
    Rectangle {
        x: 10
        y: 8
        width: parent.width - 20
        height: 38
        color: "transparent"
        border.width: 0

        Text {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 90
            text: "Миссии"
            color: root.cyan
            font.family: "Roboto"
            font.pixelSize: 13
            font.bold: false

            MouseArea {
                anchors.fill: parent
                onClicked: root.taskCreationRequested()
                cursorShape: Qt.PointingHandCursor
            }
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6

            Rectangle {
                visible: root.missionCreationMode
                width: 88
                height: 22
                radius: 2
                color: root.card
                border.color: root.cyan
                border.width: 1

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 3
                    anchors.rightMargin: 3
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: "return to auto"
                    color: root.cyan
                    font.family: "Roboto"
                    font.pixelSize: 10
                    fontSizeMode: Text.Fit
                    minimumPixelSize: 8
                    wrapMode: Text.NoWrap
                    font.bold: false
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.returnToAutoRequested()
                }
            }

            PanelSettingsButton {
                active: root.panelConfigOpen
                width: 28
                height: 28
                onClicked: {
                    root.panelConfigOpen = !root.panelConfigOpen
                    root.missionTemplateMenuRequested()
                }
            }
        }
    }

    // Compact mission row: ID, summary and hide action are separated inside one contour.
    Rectangle {
        visible: root.missionVisible
        x: 10
        y: 50
        width: parent.width - 20
        height: 40
        radius: 3
        color: root.card
        border.color: root.missionIsAutomatic ? root.automaticMissionAccent : root.divider
        border.width: 1

        Text {
            id: missionIdLabel
            x: 10
            width: Math.min(implicitWidth, Math.max(0, parent.width - x - 110))
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideNone
            text: root.missionId
            fontSizeMode: Text.Fit
            minimumPixelSize: 8
            wrapMode: Text.NoWrap
            color: root.missionIdStatusColor
            font.family: "Roboto"
            font.pixelSize: 11
            font.bold: false

        }

        Rectangle {
            x: missionIdLabel.x + missionIdLabel.width + 5
            y: 8
            width: 1
            height: parent.height - 16
            color: root.divider
        }

        Text {
            id: missionSummaryLabel
            x: missionIdLabel.x + missionIdLabel.width + 17
            width: Math.max(0, parent.width - x - 12)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: root.missionSummary
            color: root.secondary
            font.family: "Roboto"
            font.pixelSize: 10
        }

    }

    // Panel configuration is presentation-only and independent of Bottom Toolbar configuration.
    Rectangle {
        visible: root.panelConfigOpen && root.missionVisible
        x: 10
        y: 90
        width: parent.width - 20
        height: 104
        color: root.selectedSurface
        border.color: root.cyan
        border.width: 1
        z: 20

        Text {
            x: 12
            y: 10
            text: "ИНСТРУМЕНТЫ ПАНЕЛИ"
            color: root.secondary
            font.family: "Roboto"
            font.pixelSize: 10
            font.bold: false
        }

        Column {
            x: 12
            y: 32
            width: parent.width - 24
            spacing: 7

            Repeater {
                model: [
                    { "label": "Профиль миссии", "key": "analysis", "enabled": root.analysisVisible },
                    { "label": "Шаблоны миссий", "key": "templates", "enabled": root.templatesExpanded }
                ]

                delegate: Item {
                    required property var modelData
                    width: parent.width
                    height: 22

                    Text {
                        anchors.left: parent.left
                        anchors.right: toggleTrack.left
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.label
                        color: modelData.enabled ? root.text : root.secondary
                        font.family: "Roboto"
                        font.pixelSize: 15
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        id: toggleTrack
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34
                        height: 18
                        radius: 9
                        color: modelData.enabled ? "#64FF00" : "#263747"
                        border.color: modelData.enabled ? "#64FF00" : "#536575"
                        border.width: 1

                        Rectangle {
                            x: modelData.enabled ? parent.width - width - 2 : 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            radius: 7
                            color: modelData.enabled ? "#082014" : "#BFBFBF"
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {
                            if (modelData.key === "analysis") {
                                root.analysisVisible = !root.analysisVisible
                            } else if (modelData.key === "templates") {
                                // Show/hide the mission templates assigned to the current mission.
                                // Keep settings open so the operator can see and reverse the toggle.
                                root.templatesExpanded = !root.templatesExpanded
                            }
                            root.panelConfigurationChanged()
                        }
                    }
                }
            }
        }
    }

    // Canonical task templates. Detailed geometry modes (corridor, linear route,
    // point of interest) are selected inside the mission setup, not as top-level tasks.
    Flickable {
        id: templateList
        visible: (root.missionVisible || root.missionCreationMode) && root.templatesExpanded && !root.panelConfigOpen
        x: 10
        y: root.missionVisible ? 110 : 50
        width: parent.width - 20
        height: Math.max(0, Math.min(templateColumn.implicitHeight, missionControlsFrame.y - y - 8))
        contentWidth: width
        contentHeight: templateColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: templateColumn
            width: templateList.width
            spacing: 3

            Repeater {
                model: [
                    {label:"Картографирование", indices:[0,1]},
                    {label:"Мониторинг", indices:[2,3,4,5,6,7,12]},
                    {label:"Сельское хозяйство", indices:[8]},
                    {label:"Доставка грузов", indices:[9]},
                    {label:"Ретрансляция связи", indices:[10]},
                    {label:"Аэросъёмка и медиа", indices:[11]}
                ]
                delegate: Column {
                    id: group
                    required property var modelData
                    readonly property bool grouped: modelData.indices.length > 1
                    readonly property var shownIndices: modelData.indices.filter(function(i) { return root.templateIsVisible(i) })
                    readonly property bool selected: modelData.indices.some(function(i) { return root.templateIsSelected(i) })
                    readonly property var chosenIndices: shownIndices.filter(function(i) { return root.templateIsSelected(i) })
                    visible: shownIndices.length > 0 && (!root.missionCreationMode || root.manualTemplateSelection.length === 0 || selected)
                    width: templateColumn.width
                    spacing: 3
                    Rectangle {
                        id: groupButton
                        width: parent.width
                        height: 44
                        radius: 3
                        color: groupMouse.containsMouse ? "#183243" : group.selected ? root.selectedSurface : root.card
                        border.color: groupMouse.pressed || group.selected || root.flyoutOwner === groupButton ? root.cyan : root.divider
                        border.width: 1
                        Text {
                            anchors.fill: parent
                            anchors.margins: 8
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            text: group.grouped && group.chosenIndices.length === 1 ? root.templateLabel(group.chosenIndices[0]) : group.modelData.label
                            color: root.text
                            font.family: "Roboto"
                            font.pixelSize: 15
                        }
                        MouseArea {
                            id: groupMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (group.grouped) {
                                    if (root.flyoutOpen && root.flyoutOwner === groupButton) root.flyoutOpen = false
                                    else {
                                        root.flyoutOwner = groupButton
                                        root.flyoutIndices = group.shownIndices.slice()
                                        root.flyoutOpen = true
                                    }
                                } else {
                                    root.flyoutOpen = false
                                    root.chooseTemplate(group.modelData.indices[0])
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Column {
        id: templateFlyout
        z: 100
        x: root.width + (root.flyoutOpen ? 10 : 0)
        y: root.flyoutOwner ? Math.max(0, Math.min(root.height - height - 10, root.flyoutOwner.mapToItem(root, 0, 0).y)) : 0
        width: Math.max(220, widestTemplateText.width + 24)
        spacing: 6
        opacity: root.flyoutOpen ? 1 : 0
        visible: opacity > 0
        enabled: root.flyoutOpen
        Behavior on opacity { NumberAnimation { duration: root.flyoutOpen ? 180 : 150; easing.type: Easing.OutCubic } }
        Behavior on x { NumberAnimation { duration: root.flyoutOpen ? 180 : 150; easing.type: Easing.OutCubic } }
        Repeater {
            model: root.flyoutIndices
            delegate: Rectangle {
                required property int modelData
                width: templateFlyout.width
                height: 44
                radius: 3
                color: optionMouse.containsMouse ? "#183243" : root.card
                border.width: 1
                border.color: optionMouse.pressed || root.templateIsSelected(modelData) ? root.cyan : root.divider
                Text {
                    anchors.centerIn: parent
                    text: root.templateLabel(modelData)
                    color: root.text
                    font.family: "Roboto"
                    font.pixelSize: 15
                }
                MouseArea {
                    id: optionMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.chooseTemplate(modelData)
                        root.flyoutOpen = false
                    }
                }
            }
        }
    }

    Rectangle {
        id: missionControlsFrame
        x: 10
        y: (missionProfileButton.visible ? missionProfileButton.y : createMissionButton.y) - 6
        width: parent.width - 20
        height: createMissionButton.y + createMissionButton.height + 6 - y
        color: "transparent"
        border.color: "#236078"
        border.width: 1
        radius: 8
        z: 29
    }

    // Mission profile button is fixed above Create Mission, independent of template-list length.
    Rectangle {
        id: missionProfileButton
        visible: root.analysisVisible && !root.panelConfigOpen
        x: 16
        // Fixed to the bottom control zone, directly above Create Mission.
        y: createMissionButton.y - height - 12
        width: parent.width - 32
        height: 44
        radius: 2
        color: profileMouse.containsMouse ? "#183243" : root.missionProfileActive ? root.selectedSurface : root.card
        border.color: profileMouse.pressed || root.missionProfileActive ? root.cyan : root.divider
        border.width: 1
        z: 30

        Text {
            anchors.fill: parent
            text: String.fromCharCode(1055, 1056, 1054, 1060, 1048, 1051, 1068, 32, 1052, 1048, 1057, 1057, 1048, 1048)
            color: root.text
            font.family: "Roboto"
            font.pixelSize: 15
            font.bold: false
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        MouseArea {
            id: profileMouse
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            anchors.fill: parent
            onClicked: root.missionProfileRequested()
        }
    }
    Rectangle {
        id: createMissionButton
        x: 16
        y: parent.height - height - 12
        width: parent.width - 32
        height: 44
        radius: 2
        color: createMouse.containsMouse ? "#183243" : root.card
        border.color: createMouse.pressed ? root.cyan : root.divider
        border.width: 1
        z: 30

        Text {
            anchors.fill: parent
            text: "СОЗДАТЬ МИССИЮ"
            color: root.automaticMissionAccent
            font.family: "Roboto"
            font.pixelSize: 15
            font.bold: false
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }

        MouseArea {
            id: createMouse
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            anchors.fill: parent
            onClicked: {
                root.panelConfigOpen = false
                root.missionIdExpanded = false
                root.createMissionRequested()
            }
        }
    }

}
