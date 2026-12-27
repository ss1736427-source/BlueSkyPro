import QtQuick

Item {
    id: root
    width: 1920
    height: 1080

    property string taskText: ""
    property var selectedTemplateIndices: []
    property var recommendedTemplateIds: []
    property var alternativeTemplateIds: []
    property var recommendationDetails: []
    property var taskObjectives: []
    property var selectedModuleAdvice: ({modules: [], compatibilityStatus: "NO_SELECTION"})
    property var confirmedModuleAdvice: ({})
    property bool analysisPending: false
    property bool reviewAcknowledged: false
    property bool detailsOpen: false
    readonly property bool canContinue: !root.analysisPending && root.taskText.length <= 8192
                                        && root.selectedTemplateIndices.length > 0
                                        && root.selectedModuleAdvice.compatibilityStatus !== "MULTI_UAV_NOT_ADMITTED"
                                        && root.selectedModuleAdvice.compatibilityStatus !== "INPUT_REQUIRES_REVIEW"
    readonly property bool modulePreviewOnly: root.selectedTemplateIndices.length === 0 && root.alternativeTemplateIds.length === 1
    readonly property var moduleList: root.selectedModuleAdvice.modules || []
    property bool recommendationNeedsClarification: true
    property string recommendationPrompt: "Опишите задачу, чтобы получить рекомендации."
    property string keyboardLanguage: "RU"
    property bool keyboardVisible: true

    signal missionSetRequested(var templateIndices, string taskText, var templateIds)

    readonly property color bg: "#06111F"
    readonly property color panel: "#0A1B2D"
    readonly property color card: "#0B2035"
    readonly property color cyan: "#20C8F4"
    readonly property color green: "#55F28A"
    readonly property color textColor: "#E5F0FA"
    readonly property color muted: "#9FB4C9"
    readonly property color line: "#214A68"

    function selectionIds() {
        return root.selectedTemplateIndices.map(function(i) { return root.templateId(i) })
    }
    function updateModuleAdvice() {
        var ids = root.selectionIds()
        if (ids.length === 0 && root.alternativeTemplateIds.length === 1)
            ids = root.alternativeTemplateIds.slice()
        root.selectedModuleAdvice = typeof missionTemplateResolver !== "undefined" && missionTemplateResolver
                ? missionTemplateResolver.moduleAdvice(root.taskText, ids)
                : ({modules: [], compatibilityStatus: "UNKNOWN"})
    }
    function scheduleRecommendations() {
        root.analysisPending = true
        root.reviewAcknowledged = false
        root.detailsOpen = false
        root.selectedTemplateIndices = []
        root.recommendedTemplateIds = []
        root.alternativeTemplateIds = []
        root.recommendationDetails = []
        root.taskObjectives = []
        root.selectedModuleAdvice = ({modules: [], compatibilityStatus: "NO_SELECTION"})
        root.recommendationNeedsClarification = true
        root.recommendationPrompt = "Анализ задачи…"
        recommendationTimer.restart()
    }
    function refreshRecommendations() {
        root.reviewAcknowledged = false
        root.analysisPending = false
        if (typeof missionTemplateResolver === "undefined" || !missionTemplateResolver) {
            root.selectedTemplateIndices = []
            root.recommendedTemplateIds = []
            root.alternativeTemplateIds = []
            root.recommendationDetails = []
            root.taskObjectives = []
            root.recommendationNeedsClarification = true
            root.recommendationPrompt = "Автоматические рекомендации недоступны; выберите шаблон вручную."
            root.updateModuleAdvice()
            return
        }
        var result = missionTemplateResolver.resolve(root.taskText)
        var automatic = result.recommendations || []
        var alternatives = result.alternatives || []
        root.recommendationDetails = automatic.concat(alternatives)
        root.taskObjectives = result.objectives || []
        root.recommendedTemplateIds = automatic.map(function(item) { return item.templateId })
        root.alternativeTemplateIds = alternatives.map(function(item) { return item.templateId })
        root.recommendationNeedsClarification = result.needsClarification === true
        var next = []
        if (root.taskText.trim().length > 0) {
            for (var j = 0; j < 13; ++j) {
                if (root.recommendedTemplateIds.indexOf(root.templateId(j)) >= 0)
                    next.push(j)
            }
        }
        root.selectedTemplateIndices = next
        root.recommendationPrompt = root.recommendationNeedsClarification
                ? (result.clarificationPrompt || "Уточните цель миссии.")
                : "Шаблоны подобраны автоматически. Подтвердите или скорректируйте выбор."
        // Use backend's initial advice and update it if an advisory-only template
        // or an operator correction changes the selected set.
        if (root.modulePreviewOnly)
            root.updateModuleAdvice()
        else
            root.selectedModuleAdvice = result.moduleAdvice || ({modules: [], compatibilityStatus: "NO_SELECTION"})
    }
    function moduleSummary() {
        if (root.analysisPending) return ""
        if (!root.moduleList.length)
            return root.alternativeTemplateIds.length > 1 ? "Выберите вариант для подбора модулей" : ""
        var prefix = root.modulePreviewOnly ? "Предлагаемые модули: " : "Модули: "
        var labels = root.moduleList.map(function(m) { return m.label })
        if (root.selectedModuleAdvice.compatibilityStatus === "MULTI_UAV_NOT_ADMITTED")
            labels.push("мульти-БПЛА не допущен")
        return prefix + labels.join(" · ")
    }
    function detailsText() {
        var lines = []
        if (root.recommendationPrompt.length) lines.push(root.recommendationPrompt)
        for (var i = 0; i < root.recommendationDetails.length; ++i) {
            var t = root.recommendationDetails[i]
            var id = t.templateId
            var selected = root.selectionIds().indexOf(id) >= 0
            lines.push(id + " — " + t.label + (selected ? " · ВЫБРАН" : " · ВАРИАНТ")
                       + "\n" + (t.reason || "Требуется уточнение"))
        }
        if (root.moduleList.length) {
            lines.push(root.modulePreviewOnly ? "Модули варианта (не подтверждено)" : "Модули выбранной задачи")
            for (var j = 0; j < root.moduleList.length; ++j) {
                var m = root.moduleList[j]
                var sourceIds = m.templateIds || []
                var clauses = m.sourceClauses || []
                lines.push(m.moduleId + " — " + m.label + "\n" + m.reason
                           + (sourceIds.length ? " (" + sourceIds.join(", ") + ")" : "")
                           + (clauses.length ? "\nОснование: " + clauses.join("; ") : "")
                           + (m.status === "UNSUPPORTED_MULTI_UAV" ? "\nНесколько БПЛА: исполнение не допущено." : ""))
            }
        }
        var excluded = root.taskObjectives.filter(function(o) { return o.status === "EXCLUDED_OR_NEGATED" })
        if (excluded.length)
            lines.push("Исключённые действия: " + excluded.map(function(o) { return o.text }).join("; "))
        lines.push("Совместимость БПЛА, сенсоров, ограничений и маршрута проверяется существующими валидаторами. Подбор не является допуском к полёту.")
        return lines.join("\n\n")
    }

    Timer {
        id: recommendationTimer
        interval: 300
        repeat: false
        onTriggered: root.refreshRecommendations()
    }

    Component.onCompleted: {
        recommendationTimer.stop()
        root.refreshRecommendations()
        taskInput.forceActiveFocus()
    }

    function toggleTemplate(index) {
        if (root.analysisPending) return
        var next = root.selectedTemplateIndices.slice()
        var at = next.indexOf(index)
        if (at >= 0)
            next.splice(at, 1)
        else
            next.push(index)
        root.selectedTemplateIndices = next
        root.reviewAcknowledged = false
        root.updateModuleAdvice()
    }

    // Emit canonical catalog IDs (MT-01..MT-13), not presentation-only aliases.
    // This keeps task creation aligned with the Common Mission Model validator.
    function templateId(index) {
        return [
            "MT-01", "MT-02", "MT-03", "MT-04", "MT-05", "MT-06", "MT-07",
            "MT-08", "MT-09", "MT-10", "MT-11", "MT-12", "MT-13"
        ][index] || ""
    }

    function insertKey(value) {
        taskInput.forceActiveFocus()
        if (value === "BACKSPACE") {
            if (taskInput.cursorPosition > 0) {
                var p = taskInput.cursorPosition
                taskInput.remove(p - 1, p)
            }
        } else if (value === "SPACE") {
            taskInput.insert(taskInput.cursorPosition, " ")
        } else if (value === "ENTER") {
            taskInput.insert(taskInput.cursorPosition, "\n")
        } else {
            taskInput.insert(taskInput.cursorPosition, value)
        }
        taskText = taskInput.text
    }

    Rectangle {
        anchors.fill: parent
        color: root.bg
    }

    // Header / brand
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: Math.max(66, parent.height * 0.085)
        color: "#071522"
        border.color: root.line
        border.width: 1

        Text {
            anchors.left: parent.left
            anchors.leftMargin: parent.width * 0.045
            anchors.verticalCenter: parent.verticalCenter
            text: "BlueSky PRO"
            color: root.textColor
            font.family: "Roboto"
            font.pixelSize: Math.max(22, Math.min(32, parent.height * 0.38))
            font.bold: false
        }

        Text {
            anchors.centerIn: parent
            text: "СОЗДАНИЕ ЗАДАЧИ"
            color: root.textColor
            font.family: "Roboto"
            font.pixelSize: Math.max(18, Math.min(28, parent.height * 0.32))
            font.bold: false
            font.letterSpacing: 1
        }

    }

    // Task prompt field grows with entered text, while remaining inside the upper workspace.
    Rectangle {
        id: promptFrame
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.105
        anchors.leftMargin: parent.width * 0.045
        anchors.rightMargin: parent.width * 0.045
        height: Math.min(parent.height * 0.18, Math.max(parent.height * 0.075, taskInput.contentHeight + 28))
        radius: 10
        color: root.panel
        border.color: taskInput.activeFocus ? root.cyan : root.line
        border.width: 1

        TextEdit {
            id: taskInput
            anchors.fill: parent
            anchors.margins: 16
            text: root.taskText
            color: root.textColor
            selectionColor: "#24678D"
            selectedTextColor: "#FFFFFF"
            font.family: "Roboto"
            font.pixelSize: Math.max(18, Math.min(30, root.width * 0.016))
            wrapMode: TextEdit.Wrap
            selectByMouse: true
            activeFocusOnPress: true
            onTextChanged: {
                root.taskText = text
                root.scheduleRecommendations()
            }

            Text {
                anchors.fill: parent
                anchors.leftMargin: 12
                visible: taskInput.text.length === 0
                text: "Опишите задачу… например: обследовать территорию площадью 5 км²"
                color: root.muted
                font: taskInput.font
                wrapMode: Text.Wrap
                verticalAlignment: Text.AlignVCenter
            }
        }

        Rectangle {
            width: 34
            height: 34
            radius: 17
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            color: "#173B57"
            visible: taskInput.text.length > 0

            Text {
                anchors.centerIn: parent
                text: "×"
                color: root.textColor
                font.pixelSize: 24
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    taskInput.text = ""
                    root.taskText = ""
                    taskInput.forceActiveFocus()
                }
            }
        }
    }

    Rectangle {
        id: recommendationPanel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: parent.width * 0.045
        anchors.rightMargin: parent.width * 0.045
        anchors.top: promptFrame.bottom
        anchors.topMargin: 6
        height: Math.max(28, Math.min(52, root.height * 0.045)) + (moduleSummaryText.visible ? 20 : 0)
        radius: 6
        color: "#10263A"
        border.color: root.recommendationNeedsClarification ? root.line : root.cyan
        border.width: 1

        Column {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 108
            anchors.topMargin: 4
            anchors.bottomMargin: 4
            spacing: 1
            Text {
                width: parent.width
                height: Math.max(20, parent.height - (moduleSummaryText.visible ? 21 : 0))
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                color: root.recommendationNeedsClarification ? root.muted : root.cyan
                font.family: "Roboto"
                font.pixelSize: Math.max(11, Math.min(15, root.width * 0.008))
                textFormat: Text.PlainText
                text: root.recommendationPrompt
            }
            Text {
                id: moduleSummaryText
                width: parent.width
                height: 20
                visible: text.length > 0
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
                color: root.selectedModuleAdvice.compatibilityStatus === "MULTI_UAV_NOT_ADMITTED" ? "#FFD339" : root.textColor
                font.family: "Roboto"
                font.pixelSize: Math.max(11, Math.min(14, root.width * 0.0075))
                textFormat: Text.PlainText
                text: root.moduleSummary()
            }
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.analysisPending && (root.recommendationDetails.length > 0 || root.taskObjectives.length > 0 || root.moduleList.length > 0)
            text: "Подробнее ›"
            color: root.cyan
            font.family: "Roboto"
            font.pixelSize: 13
            MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: root.detailsOpen = true }
        }
    }

    // All 13 mission templates are shown at entry; multiple templates may be selected.
    Grid {
        id: templates
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: parent.width * 0.045
        anchors.rightMargin: parent.width * 0.045
        anchors.top: recommendationPanel.bottom
        anchors.topMargin: 8
        property int columnCount: root.width >= 1500 ? 7 : root.width >= 1000 ? 5 : 3
        columns: columnCount
        spacing: 12
        property real tileWidth: (width - spacing * (columnCount - 1)) / columnCount
        property int rowCount: Math.ceil(13 / columnCount)
        property real upperSpace: (root.keyboardVisible ? root.height - keyboardPanel.height : root.height)
                                  - (recommendationPanel.y + recommendationPanel.height + 8) - 66
        property real tileHeight: Math.max(40, Math.min(76, root.height * 0.075,
                                  (upperSpace - (rowCount - 1) * spacing) / rowCount))

        Repeater {
            model: [
                { id: "MAPPING", shortName: "КАРТОГРАФИЯ", fullName: "Картографирование территории" },
                { id: "3D_MAPPING", shortName: "3D-МОДЕЛЬ", fullName: "3D-картография и реконструкция" },
                { id: "INSPECTION", shortName: "ИНСПЕКЦИЯ", fullName: "Инспекция объектов и инфраструктуры" },
                { id: "CONSTRUCTION_MONITORING", shortName: "СТРОЙКА", fullName: "Мониторинг строительства" },
                { id: "PERIMETER_MONITORING", shortName: "ПЕРИМЕТР", fullName: "Мониторинг территории и периметра" },
                { id: "SEARCH_AND_RESCUE", shortName: "ПОИСК / SAR", fullName: "Поиск и спасение" },
                { id: "FIRE_EMERGENCY", shortName: "ПОЖАР / ЧС", fullName: "Пожарный мониторинг и ЧС" },
                { id: "ENVIRONMENTAL_MONITORING", shortName: "ЭКОЛОГИЯ", fullName: "Экологический и природный мониторинг" },
                { id: "AGRICULTURE", shortName: "АГРО", fullName: "Сельское хозяйство" },
                { id: "DELIVERY", shortName: "ДОСТАВКА", fullName: "Доставка грузов" },
                { id: "COMMUNICATION_RELAY", shortName: "РЕТРАНСЛЯЦИЯ", fullName: "Ретрансляция связи" },
                { id: "AERIAL_MEDIA", shortName: "АЭРОСЪЁМКА", fullName: "Аэрофотосъёмка и медиапроизводство" },
                { id: "C_UAS", shortName: "C-UAS", fullName: "Обнаружение и наблюдение за БПЛА" }
            ]

            delegate: Rectangle {
                required property int index
                required property var modelData
                width: templates.tileWidth
                height: templates.tileHeight
                radius: 8
                color: root.selectedTemplateIndices.indexOf(index) >= 0 ? "#103A35" : root.card
                border.color: root.selectedTemplateIndices.indexOf(index) >= 0 ? root.green : ((root.recommendedTemplateIds.indexOf(root.templateId(index)) >= 0 || root.alternativeTemplateIds.indexOf(root.templateId(index)) >= 0) ? root.cyan : root.line)
                border.width: 1

                Column {
                    anchors.centerIn: parent
                    width: parent.width - 12
                    spacing: 4

                    Text {
                        width: parent.width
                        text: modelData.shortName
                        color: root.selectedTemplateIndices.indexOf(index) >= 0 ? root.green : root.textColor
                        font.family: "Roboto"
                        font.pixelSize: Math.max(10, Math.min(16, root.width * 0.0085))
                        font.bold: false
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        visible: templates.tileHeight > 60
                        text: modelData.fullName
                        color: root.muted
                        font.family: "Roboto"
                        font.pixelSize: Math.max(9, Math.min(11, root.width * 0.006))
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 6
                    anchors.topMargin: 4
                    visible: root.alternativeTemplateIds.indexOf(root.templateId(index)) >= 0 || (root.recommendedTemplateIds.indexOf(root.templateId(index)) >= 0 && root.selectedTemplateIndices.indexOf(index) >= 0)
                    text: root.alternativeTemplateIds.indexOf(root.templateId(index)) >= 0 ? "ВАРИАНТ" : "АВТО"
                    color: root.cyan
                    font.pixelSize: 9
                    font.bold: false
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.toggleTemplate(index)
                }
            }
        }
    }

    Rectangle {
        id: continueButton
        anchors.right: parent.right
        anchors.rightMargin: parent.width * 0.045
        anchors.top: templates.bottom
        anchors.topMargin: 12
        width: Math.max(210, Math.min(300, parent.width * 0.19))
        height: Math.max(42, Math.min(54, parent.height * 0.055))
        radius: 7
        color: root.canContinue ? "#103A35" : "#172536"
        border.color: root.canContinue ? root.green : root.line
        border.width: 1
        opacity: root.canContinue ? 1 : 0.55

        Row {
            anchors.centerIn: parent
            spacing: 16
            Text {
                text: root.recommendationNeedsClarification && !root.reviewAcknowledged && root.canContinue ? "ПОДТВЕРДИТЬ ВЫБОР" : "ПРОДОЛЖИТЬ"
                color: root.textColor
                font.family: "Roboto"
                font.pixelSize: 14
                font.bold: false
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                text: "→"
                color: root.green
                font.pixelSize: 22
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: root.canContinue
            onClicked: {
                // A mixed/unclear task may contain auto-selected objectives.
                // Explicitly review the selected set before moving on.
                if (root.recommendationNeedsClarification && !root.reviewAcknowledged) {
                    root.reviewAcknowledged = true
                    return
                }
                var confirmed = root.selectionIds()
                root.updateModuleAdvice()
                // Capture operator confirmation of the advisory requirements,
                // never an operational approval or a validated module execution plan.
                if (root.selectedModuleAdvice.compatibilityStatus === "MULTI_UAV_NOT_ADMITTED" ||
                        root.selectedModuleAdvice.compatibilityStatus === "INPUT_REQUIRES_REVIEW") return
                root.confirmedModuleAdvice = Object.assign({}, root.selectedModuleAdvice, {
                    operatorConfirmed: true,
                    sourceTask: root.taskText,
                    confirmedTemplateIds: confirmed,
                    flightReleaseEligible: false
                })
                var suggested = root.recommendedTemplateIds.slice()
                for (var k = 0; k < root.alternativeTemplateIds.length; ++k)
                    if (suggested.indexOf(root.alternativeTemplateIds[k]) < 0)
                        suggested.push(root.alternativeTemplateIds[k])
                if (typeof missionTemplateResolver !== "undefined" && missionTemplateResolver && root.taskText.trim().length > 0) {
                    if (!missionTemplateResolver.recordFeedback(root.taskText, suggested, confirmed))
                        console.warn("Mission intent feedback could not be stored")
                }
                root.missionSetRequested(root.selectedTemplateIndices, root.taskText, confirmed)
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        z: 100
        visible: root.detailsOpen
        color: "#A006111F"
        MouseArea { anchors.fill: parent; onClicked: root.detailsOpen = false }
        Rectangle {
            width: Math.min(root.width - 30, 1000)
            height: Math.min(root.height - 30, 620)
            anchors.centerIn: parent
            radius: 8
            color: root.panel
            border.color: root.cyan
            border.width: 1
            MouseArea { anchors.fill: parent }
            Text {
                id: detailHeading
                anchors.left: parent.left; anchors.leftMargin: 16
                anchors.top: parent.top; anchors.topMargin: 12
                text: "Подбор шаблонов и модулей"
                color: root.cyan
                font.family: "Roboto"; font.pixelSize: 16
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 16
                anchors.verticalCenter: detailHeading.verticalCenter
                text: "ЗАКРЫТЬ ×"
                color: root.textColor
                font.family: "Roboto"; font.pixelSize: 14
                MouseArea { anchors.fill: parent; anchors.margins: -8; onClicked: root.detailsOpen = false }
            }
            Flickable {
                clip: true
                anchors.left: parent.left; anchors.right: parent.right
                anchors.top: detailHeading.bottom; anchors.bottom: parent.bottom
                anchors.margins: 16
                contentHeight: detailContent.implicitHeight
                contentWidth: width
                flickableDirection: Flickable.VerticalFlick
                Text {
                    id: detailContent
                    width: parent.width
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.family: "Roboto"; font.pixelSize: 15
                    color: root.textColor
                    text: root.detailsOpen ? root.detailsText() : ""
                }
            }
        }
    }

    // On-screen Russian keyboard is visible by default for tablet operation.
    Rectangle {
        id: keyboardPanel
        visible: root.keyboardVisible
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: Math.min(parent.height * 0.43, 470)
        color: "#0D2034"
        border.color: root.line
        border.width: 1

        Column {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            Repeater {
                model: root.keyboardLanguage === "RU" ? [
                    ["Й","Ц","У","К","Е","Н","Г","Ш","Щ","З","Х","BACKSPACE"],
                    ["Ф","Ы","В","А","П","Р","О","Л","Д","Ж","Э","ENTER"],
                    ["SHIFT","Я","Ч","С","М","И","Т","Ь","Б","Ю","Ё","SHIFT"]
                ] : [
                    ["Q","W","E","R","T","Y","U","I","O","P","BACKSPACE"],
                    ["A","S","D","F","G","H","J","K","L","ENTER"],
                    ["SHIFT","Z","X","C","V","B","N","M","SHIFT"]
                ]

                delegate: Row {
                    id: keyRow
                    required property var modelData
                    width: parent.width
                    height: (parent.height - 56) / 4
                    spacing: 8

                    Repeater {
                        model: modelData
                        delegate: Rectangle {
                            required property string modelData
                            width: (keyRow.width - keyRow.spacing * (keyRow.modelData.length - 1)) / keyRow.modelData.length
                            height: parent.height
                            radius: 7
                            color: modelData === "BACKSPACE" || modelData === "ENTER" || modelData === "SHIFT" ? "#142D45" : "#263D54"
                            border.color: "#304E68"
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: modelData === "BACKSPACE" ? "⌫" : modelData === "ENTER" ? "↵" : modelData === "SHIFT" ? "⇧" : modelData
                                color: root.textColor
                                font.family: "Roboto"
                                font.pixelSize: Math.max(14, Math.min(24, root.width * 0.013))
                            }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: {
                                    if (modelData === "SHIFT") {
                                        root.keyboardLanguage = root.keyboardLanguage === "RU" ? "EN" : "RU"
                                    } else {
                                        root.insertKey(modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Row {
                width: parent.width
                height: 44
                spacing: 8

                Rectangle {
                    width: parent.width * 0.12
                    height: parent.height
                    radius: 7
                    color: "#142D45"
                    border.color: "#304E68"
                    Text { anchors.centerIn: parent; text: "?123"; color: root.textColor; font.pixelSize: 15 }
                    MouseArea { anchors.fill: parent; onClicked: root.insertKey("-") }
                }
                Rectangle {
                    width: parent.width * 0.09
                    height: parent.height
                    radius: 7
                    color: "#142D45"
                    border.color: "#304E68"
                    Text { anchors.centerIn: parent; text: "RU"; color: root.textColor; font.pixelSize: 15 }
                    MouseArea { anchors.fill: parent; onClicked: root.keyboardLanguage = root.keyboardLanguage === "RU" ? "EN" : "RU" }
                }
                Rectangle {
                    width: parent.width * 0.55
                    height: parent.height
                    radius: 7
                    color: "#263D54"
                    border.color: "#304E68"
                    Text { anchors.centerIn: parent; text: "Пробел"; color: root.textColor; font.pixelSize: 16 }
                    MouseArea { anchors.fill: parent; onClicked: root.insertKey("SPACE") }
                }
                Rectangle {
                    width: parent.width * 0.09
                    height: parent.height
                    radius: 7
                    color: "#142D45"
                    border.color: "#304E68"
                    Text { anchors.centerIn: parent; text: "."; color: root.textColor; font.pixelSize: 18 }
                    MouseArea { anchors.fill: parent; onClicked: root.insertKey(".") }
                }
                Rectangle {
                    width: parent.width * 0.12
                    height: parent.height
                    radius: 7
                    color: "#142D45"
                    border.color: "#304E68"
                    Text { anchors.centerIn: parent; text: root.keyboardVisible ? "Скрыть" : "⌨"; color: root.textColor; font.pixelSize: 13 }
                    MouseArea { anchors.fill: parent; onClicked: root.keyboardVisible = !root.keyboardVisible }
                }
            }
        }
    }
    Rectangle {
        visible: !root.keyboardVisible
        z: 10
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: 20
        anchors.bottomMargin: 18
        width: 58
        height: 44
        radius: 7
        color: "#142D45"
        border.color: root.cyan
        Text {
            anchors.centerIn: parent
            text: "⌨"
            color: root.textColor
            font.pixelSize: 22
        }
        MouseArea {
            anchors.fill: parent
            onClicked: {
                root.keyboardVisible = true
                taskInput.forceActiveFocus()
            }
        }
    }

}
