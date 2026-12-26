import QtQuick
import QtCore
import QtQuick.Controls
import QtWebEngine
import "UavReferenceCatalog.js" as UavCatalog

Item {
    id: root
    readonly property var typeRecords: UavCatalog.types
    readonly property var modelRecords: UavCatalog.models
    property int selectedTypeIndex: 0
    property int selectedModelIndex: -1

    readonly property var selectedType: selectedTypeIndex >= 0 && selectedTypeIndex < typeRecords.length
        ? typeRecords[selectedTypeIndex] : null
    // Browse-only secondary classifications; canonical typeId and planning contracts remain unchanged.
    readonly property var secondaryTypes: ({
        "DJI-M30D":["UAV-TYPE-001"], "DJI-M30TD":["UAV-TYPE-001"],
        "DJI-M350-RTK":["UAV-TYPE-010"], "DJI-M300-RTK":["UAV-TYPE-010"],
        "DJI-M4T":["UAV-TYPE-008","UAV-TYPE-009"]
    })
    readonly property var visibleModels: selectedType ? modelRecords.filter(function(m) {
        return m.typeId === selectedType.id || (root.secondaryTypes[m.id] || []).indexOf(selectedType.id) >= 0
    }).sort(function(a,b) {
        return a.manufacturer.localeCompare(b.manufacturer) || a.model.localeCompare(b.model)
    }) : []

    readonly property color bg: "#07121D"
    readonly property color card: "#102333"
    readonly property color line: "#233B4D"
    readonly property color fg: "#EDF5FC"
    readonly property color muted: "#A2B4C6"
    readonly property color cyan: "#08B9F2"
    readonly property color amber: "#F5C542"

    Rectangle { anchors.fill: parent; color: root.bg }
    Column {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 14

        Row {
            width: parent.width
            spacing: 12
            Column {
                width: parent.width - statusBadge.width - 12
                spacing: 4
                Text { text: "СПРАВОЧНИК БЕСПИЛОТНЫХ ВОЗДУШНЫХ СУДОВ"; color: root.fg; font.pixelSize: 21; font.bold: false }
                Text { text: "Типы платформ и справочные модели для планирования"; color: root.muted; font.pixelSize: 12 }
            }
            Rectangle {
                id: statusBadge
                width: 142; height: 30; radius: 5
                color: "#4A3B16"; border.color: "#8B7025"
                Text { anchors.centerIn: parent; text: "REFERENCE ONLY"; color: root.amber; font.pixelSize: 10; font.bold: false }
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.Wrap
            color: root.muted
            font.pixelSize: 11
            text: "Справочные значения производителя. Не являются утверждённой конфигурацией конкретного борта или эксплуатационными ограничениями. Неизвестные параметры не подменяются расчётными догадками."
        }

        Row {
            width: parent.width
            height: 38
            spacing: 6
            Repeater {
                model: root.typeRecords
                delegate: Rectangle {
                    required property var modelData
                    required property int index
                    width: Math.max(0, (parent.width - (root.typeRecords.length - 1) * 6) / root.typeRecords.length)
                    clip: true
                    height: 34; radius: 4
                    color: root.selectedTypeIndex === index ? "#07517A" : root.card
                    border.color: root.selectedTypeIndex === index ? root.cyan : root.line
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        text: modelData.name
                        color: root.fg
                        height: parent.height - 6
                        font.pixelSize: 12
                        minimumPixelSize: 1
                        fontSizeMode: Text.HorizontalFit
                        wrapMode: Text.NoWrap
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.selectedModelIndex = -1; root.selectedTypeIndex = index } }
                }
            }
        }

        Rectangle {
        id: passportDialog
        width: parent.width
        height: Math.max(0, parent.height - y)
        radius: 6
        color: root.bg
        readonly property var passport: root.visibleModels.length ? UavCatalog.passportCard(root.visibleModels[Math.max(0, Math.min(root.selectedModelIndex, root.visibleModels.length - 1))].id) : null
        Settings { id: moduleSettings; category: "UavReferenceModules"; property string selections: "{}" }
        readonly property var choices: {
            try { return JSON.parse(moduleSettings.selections) || ({}) }
            catch (err) { return ({}) }
        }
        readonly property var modules: passport ? UavCatalog.modulesFor(passport.modelId) : []
        readonly property var documents: passport ? UavCatalog.documentsFor(passport.modelId) : []
        property int expandedModule: -1
        property bool showModulePassport: false
        onPassportChanged: {
            currentIndex = 0
            expandedModule = -1
            showModulePassport = false
        }
        onCurrentIndexChanged: {
            expandedModule = -1
            showModulePassport = false
            if (equipmentList) equipmentList.positionViewAtBeginning()
            if (docList) docList.positionViewAtBeginning()
        }
        function toggleModule(i,details,keep) {
            expandedModule = !keep && expandedModule === i ? -1 : i
            showModulePassport = !!details
            Qt.callLater(function() {
                equipmentList.forceLayout()
                if (expandedModule >= 0) equipmentList.positionViewAtIndex(expandedModule,ListView.Beginning)
            })
        }
        function openSource(url,terms) {
            if (!passport || !url) return
            if (/\.pdf($|#)/i.test(url)) { Qt.openUrlExternally(url); return }
            sourceDialog.documentUrl = url
            sourceDialog.documentTitle = passport.model + " · " + sectionNames[currentIndex]
            sourceDialog.terms = terms
            sourceDialog.open()
        }
        property int currentIndex: 0
        property var sections: ["mass", "motion", "environment", "energy", "equipment", "documentation"]
        property var sectionNames: ["Масса", "Динамика", "Допустимые условия", "Энергия", "Оборудование", "Документация"]
        readonly property bool thematicAvailable: passport !== null && ["DJI-MAVIC-3E","DJI-MAVIC-3T","DJI-M350-RTK"].indexOf(passport.modelId) >= 0
        readonly property var fragments: passport && passport.modelId === "DJI-M350-RTK" ? [
            [{names:["Max Takeoff Weight"]}],
            [{names:["Max Ascent Speed"]}],
            [{names:["Max Wind Speed Resistance"]}],
            [{names:["Max Flight Time"]}],
            [{names:["Supported DJI Gimbals"]}]
        ] : [
            [{names:["Weight (with propellers, without accessories)","Вес (с пропеллерами, без принадлежностей) [1]"]},{names:["Max Takeoff Weight","Максимальный взлетный вес"]}],
            [{names:["Max Ascent Speed","Максимальная скорость подъема"]},{names:["Max Descent Speed","Максимальная скорость спуска"]},{names:["Max Horizontal Speed (at sea level, no wind)","Максимальная скорость полета (на уровне моря, без ветра)"]},{names:["Max Pitch Angle","Максимальный угол тангажа"]},{names:["Max Angular Velocity","Максимальная угловая скорость"]}],
            [{names:["Max Wind Speed Resistance","Максимальное сопротивление скорости ветра"]},{names:["Max Takeoff Altitude","Максимальная высота взлета над уровнем моря"]},{names:["Operating Temperature Range"],before:["Wide Camera"]}],
            [{names:["Max Flight Time (no wind)","Максимальное время полета (без ветра)"]},{names:["Max Hovering Time (no wind)","Максимальное время зависания (без ветра)"]},{names:["Capacity"],after:["Battery"],before:["Charger"]},{names:["Standard Voltage"],after:["Battery"],before:["Charger"]},{names:["Energy"],after:["Battery"],before:["Charger"]}],
            [{names:["Wide Camera"]},{names:["Max Image Size"],after:["Wide Camera"],before:["Tele Camera","Телекамера"]},{names:["Shutter Speed"],after:["Wide Camera"],before:["Tele Camera","Телекамера"]},{names:["GNSS"],before:["Wide Camera"]},{names:["RTK Module"]},{names:["Gimbal"]}]
        ]
        readonly property var labels: ({
            massKg:"Масса БПЛА", massWithBatteryKg:"Масса с АКБ", mtowKg:"Макс. взлётная масса", maxPayloadKg:"Полезная нагрузка", wingspanM:"Размах крыла",
            maxSpeedMps:"Макс. скорость", cruiseSpeedMps:"Крейсерская скорость", minimumSpeedMps:"Мин. скорость", maximumAscentSpeedMps:"Скорость набора", maximumDescentSpeedMps:"Скорость снижения", minimumTurnRadiusM:"Радиус разворота", maximumLateralAccelerationMps2:"Боковое ускорение", maximumBankAngleRad:"Угол крена", brakingAccelerationMps2:"Тормозное ускорение",
            maxWindMps:"Макс. ветер", sustainedWindMps:"Устойчивый ветер", gustWindMps:"Порывы ветра", groundWindLimitMps:"Ветер у поверхности", maxAltitudeAglM:"Высота AGL", maxAltitudeMslM:"Высота AMSL", temperature:"Рабочая температура", ip:"Степень защиты IP",
            battery:"Тип АКБ", batteryEnergyWh:"Энергозапас АКБ", maxFlightTimeMin:"Время полёта (тест)", maxHoverTimeMin:"Время висения (тест)", maxFlightRangeKm:"Дальность (справ.)", batteryCapacityMah:"Ёмкость АКБ", batteryVoltageV:"Вольтаж АКБ", energyConsumption:"Расход энергии",
            gnss:"Навигация", rtk:"RTK", payload:"Оборудование", cameraWidthPx:"Ширина кадра", cameraHeightPx:"Высота кадра", focalLengthMm:"Фокусное расстояние", pixelPitchUm:"Размер пикселя", minimumCaptureIntervalS:"Интервал съёмки"
        })
        readonly property var units: ({
            massKg:" кг",massWithBatteryKg:" кг",mtowKg:" кг",maxPayloadKg:" кг",wingspanM:" м",maxSpeedMps:" м/с",cruiseSpeedMps:" м/с",minimumSpeedMps:" м/с",maximumAscentSpeedMps:" м/с",maximumDescentSpeedMps:" м/с",minimumTurnRadiusM:" м",maximumLateralAccelerationMps2:" м/с²",maximumBankAngleRad:" рад",brakingAccelerationMps2:" м/с²",maxWindMps:" м/с",sustainedWindMps:" м/с",gustWindMps:" м/с",groundWindLimitMps:" м/с",maxAltitudeAglM:" м",maxAltitudeMslM:" м",batteryEnergyWh:" Вт·ч",maxFlightTimeMin:" мин",maxHoverTimeMin:" мин",maxFlightRangeKm:" км",batteryCapacityMah:" мА·ч",batteryVoltageV:" В",cameraWidthPx:" px",cameraHeightPx:" px",focalLengthMm:" мм",pixelPitchUm:" мкм",minimumCaptureIntervalS:" с"
        })
        function fieldsFor(index) {
            if (!passport) return []
            var group = passport[sections[index]] || {}
            var result = Object.keys(group).filter(function(key) { return key !== "wingspanM" || passport.motionClass !== "MULTIROTOR" }).map(function(key) { return {key:key, field:group[key]} })
            if (index === 3) {
                var ref = passport.standardConfigurationReference || {}
                ;["batteryCapacityMah","batteryVoltageV","energyConsumption"].forEach(function(key) {
                    result.push({key:key,field:{value:ref[key] === undefined ? null : ref[key]}})
                })
            }
            return result
        }
        function displayValue(key, field) {
            return !field || field.value === null || field.value === undefined ? "Не определено" : String(field.value) + (units[key] || "")
        }
        readonly property var activeFields: fieldsFor(currentIndex)
        readonly property int rowCount: Math.max(1, Math.ceil(activeFields.length / 2))
        Text {
            anchors.centerIn: parent
            visible: !passportDialog.passport
            text: "Нет моделей в справочнике"
            color: root.muted
        }
        Column {
            visible: passportDialog.passport !== null
            anchors.fill: parent
            anchors.margins: 8
            spacing: 12
            Row {
                id: passportHeader
                width: parent.width
                height: 76
                spacing: 12
                Column {
                    width: Math.floor(parent.width * 0.29)
                    spacing: 5
                    Text {
                        width: parent.width
                        text: passportDialog.passport ? passportDialog.passport.manufacturer + " " + passportDialog.passport.model : ""
                        color: root.fg; font.pixelSize: 20; font.bold: true; elide: Text.ElideRight
                    }

                }
                ComboBox {
                    id: modelSelector
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(100, parent.width - Math.floor(parent.width * 0.29) - modelIcon.width - 24)
                    model: root.visibleModels.map(function(m) { return m.manufacturer + " " + m.model })
                    currentIndex: root.visibleModels.length ? Math.max(0, Math.min(root.selectedModelIndex, root.visibleModels.length - 1)) : -1
                    onActivated: function(index) { root.selectedModelIndex = index; passportDialog.currentIndex = 0 }
                    contentItem: Text {
                        leftPadding: 10; rightPadding: 24
                        text: modelSelector.displayText
                        color: root.fg; font.pixelSize: 13
                        verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight
                    }
                    background: Rectangle { color: root.card; radius: 4; border.color: modelSelector.activeFocus ? root.cyan : root.line }
                    indicator: Text { x: parent.width - 20; anchors.verticalCenter: parent.verticalCenter; text: "⌄"; color: root.muted }
                    delegate: ItemDelegate {
                        required property string modelData
                        required property int index
                        width: modelSelector.width
                        contentItem: Text { text: modelData; color: root.fg; font.pixelSize: 13; elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter }
                        background: Rectangle { color: highlighted ? "#07517A" : root.card }
                        highlighted: modelSelector.highlightedIndex === index
                    }
                    popup: Popup {
                        y: modelSelector.height
                        width: modelSelector.width
                        height: Math.min(360, contentItem.implicitHeight + 2)
                        padding: 1
                        contentItem: ListView { clip: true; implicitHeight: contentHeight; model: modelSelector.delegateModel; currentIndex: modelSelector.highlightedIndex }
                        background: Rectangle { color: root.card; border.color: root.line; radius: 4 }
                    }
                }

                Image {
                    id: modelIcon
                    width: 60; height: 48
                    anchors.verticalCenter: parent.verticalCenter
                    fillMode: Image.PreserveAspectFit
                    source: passportDialog.passport && passportDialog.passport.motionClass === "FIXED_WING" ? "assets/uav_fixed_wing.svg" : passportDialog.passport && passportDialog.passport.motionClass === "VTOL" ? "assets/uav_vtol.svg" : "assets/uav_multirotor.svg"
                }

            }
            Rectangle { width: parent.width; height: 1; color: root.line }
            Row {
                width: parent.width
                height: Math.max(0, parent.height - passportHeader.height - passportInfo.height - 37)
                spacing: 12
                Column {
                    width: Math.floor(parent.width * 0.28)
                    height: parent.height
                    spacing: 6
                    Repeater {
                        model: passportDialog.sectionNames
                        delegate: Rectangle {
                            required property string modelData
                            required property int index
                            width: parent.width
                            height: Math.max(0,(parent.height - 30)/6)
                            radius: 5
                            color: passportDialog.currentIndex === index ? "#07517A" : root.card
                            border.color: passportDialog.currentIndex === index ? root.cyan : root.line
                            Text { anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; wrapMode: Text.Wrap; color: root.fg; text: modelData; font.pixelSize: 13 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: passportDialog.currentIndex = index }
                        }
                    }
                }
                Rectangle {
                    color: root.card; border.color: root.line; radius: 5
                    width: parent.width - Math.floor(parent.width * 0.28) - 12
                    height: parent.height
                    ListView {
                        id: docList
                        visible: passportDialog.currentIndex === 5
                        anchors.fill: parent
                        anchors.margins: 10
                        clip: true
                        model: passportDialog.documents
                        delegate: Rectangle {
                            required property var modelData
                            width: docList.width
                            height: Math.max(34,Math.floor(docList.height / Math.max(1,docList.count)))
                            color: docArea.containsMouse ? "#13394C" : "transparent"
                            Text {
                                anchors.fill: parent
                                anchors.margins: 6
                                text: modelData.name
                                color: root.cyan
                                font.pixelSize: 14
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 10
                                verticalAlignment: Text.AlignVCenter
                                elide: Text.ElideRight
                            }
                            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.line }
                            MouseArea {
                                id: docArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Qt.openUrlExternally(modelData.url)
                            }
                        }
                    }
                    ListView {
                        id: equipmentList
                        visible: passportDialog.currentIndex === 4
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 4
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        model: passportDialog.modules
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                        delegate: Rectangle {
                            id: moduleRow
                            required property var modelData
                            required property int index
                            readonly property bool expanded: passportDialog.expandedModule === index
                            readonly property bool details: expanded && passportDialog.showModulePassport
                            readonly property string keyId: (passportDialog.passport ? passportDialog.passport.modelId : "") + "|" + modelData.name
                            readonly property string choice: String(passportDialog.choices[keyId] || modelData.options[0])
                            visible: !passportDialog.showModulePassport || expanded
                            width: equipmentList.width - 8
                            height: !visible ? 0 : 34 + (expanded ? inner.implicitHeight + 10 : 0)
                            color: root.card
                            border.color: expanded ? root.cyan : root.line
                            radius: 5
                            Rectangle {
                                width: parent.width - 2
                                x: 1; y: 1
                                height: 32
                                radius: 4
                                color: moduleRow.expanded ? "#13394C" : "transparent"
                                Text {
                                    anchors.fill: parent
                                    anchors.leftMargin: 9
                                    anchors.rightMargin: 9
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                    font.pixelSize: 14
                                    color: moduleRow.expanded ? root.cyan : root.fg
                                    text: (moduleRow.details ? "Паспорт модуля · " : "") + moduleRow.modelData.name
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: passportDialog.toggleModule(moduleRow.index,false)
                                }
                            }
                            Column {
                                id: inner
                                visible: moduleRow.expanded
                                x: 9; y: 38
                                width: parent.width - 18
                                spacing: 6
                                Row {
                                    width: parent.width
                                    spacing: 6
                                    Text {
                                        width: Math.floor(parent.width * 0.4)
                                        height: 30
                                        text: moduleRow.modelData.setting
                                        color: root.muted
                                        font.pixelSize: 12
                                        fontSizeMode: Text.HorizontalFit
                                        minimumPixelSize: 9
                                        verticalAlignment: Text.AlignVCenter
                                    }
                                    ComboBox {
                                        id: optionBox
                                        height: 30
                                        width: parent.width - Math.floor(parent.width * 0.4) - 6
                                        model: moduleRow.modelData.options
                                        currentIndex: Math.max(0,moduleRow.modelData.options.indexOf(moduleRow.choice))
                                        font.pixelSize: 12
                                        palette.button: root.bg
                                        palette.buttonText: root.fg
                                        palette.text: root.fg
                                        palette.base: root.card
                                        palette.highlight: "#07517A"
                                        onActivated: function(i) {
                                            var next = Object.assign({},passportDialog.choices)
                                            next[moduleRow.keyId] = moduleRow.modelData.options[i]
                                            moduleSettings.selections = JSON.stringify(next)
                                        }
                                    }
                                }
                                Grid {
                                    width: parent.width
                                    columns: width < 310 ? 1 : 2
                                    columnSpacing: 8
                                    rowSpacing: 4
                                    Repeater {
                                        model: !moduleRow.expanded ? [] : moduleRow.details ? moduleRow.modelData.facts : moduleRow.modelData.facts.slice(0,2)
                                        delegate: Column {
                                            required property var modelData
                                            width: (parent.width - (parent.columns-1)*8)/parent.columns
                                            height: 49
                                            Text { width: parent.width; text: modelData[0]; color: root.muted; font.pixelSize: 11; elide: Text.ElideRight }
                                            Text { width: parent.width; height: 33; text: modelData[1]; color: root.fg; font.pixelSize: 13; fontSizeMode: Text.Fit; minimumPixelSize: 9; wrapMode: Text.Wrap; elide: Text.ElideRight }
                                        }
                                    }
                                }
                                Row {
                                    width: parent.width
                                    spacing: 6
                                    Repeater {
                                        model: [moduleRow.details ? "К настройкам" : "Паспорт модуля","Документация"]
                                        delegate: Rectangle {
                                            required property int index
                                            required property string modelData
                                            width: (parent.width-6)/2
                                            height: 30
                                            color: "#07517A"; radius: 4
                                            Text {
                                                anchors.fill: parent; anchors.margins: 4
                                                text: modelData; color: root.fg
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                                font.pixelSize: 12; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 9
                                                elide: Text.ElideRight
                                            }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    if (index===0) passportDialog.toggleModule(moduleRow.index,!moduleRow.details,true)
                                                    else passportDialog.openSource(moduleRow.modelData.source,[{names:[moduleRow.modelData.heading]}])
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Grid {
                    visible: passportDialog.currentIndex < 4
                    anchors.fill: parent; anchors.margins: 12
                    columns: 2
                    columnSpacing: 12
                    rowSpacing: 6
                    Repeater {
                        model: passportDialog.activeFields
                        delegate: Item {
                            required property var modelData
                            width: (parent.width - parent.columnSpacing)/2
                            height: Math.max(0,(parent.height - (passportDialog.rowCount-1)*parent.rowSpacing)/passportDialog.rowCount)
                            Text {
                                id: fieldLabel
                                width: parent.width
                                height: parent.height * 0.43
                                text: passportDialog.labels[modelData.key] || modelData.key
                                color: root.muted; font.pixelSize: 12; wrapMode: Text.Wrap
                                fontSizeMode: Text.Fit; minimumPixelSize: 9
                            }
                            Text {
                                anchors.top: fieldLabel.bottom
                                anchors.bottom: fieldLine.top
                                width: parent.width
                                text: passportDialog.displayValue(modelData.key,modelData.field)
                                color: text === "Не определено" ? root.amber : root.fg
                                font.pixelSize: 16; font.bold: true; wrapMode: Text.Wrap
                                fontSizeMode: Text.Fit; minimumPixelSize: 9
                                verticalAlignment: Text.AlignVCenter
                            }
                            Rectangle { id: fieldLine; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.line }
                        }
                    }
                    }
                }
            }
            Text {
                id: passportInfo
                width: parent.width
                text: passportDialog.currentIndex === 4 ? "Настройки справочника · без передачи на борт"
                    : passportDialog.currentIndex === 5 ? "" : "Источник · " + passportDialog.sectionNames[passportDialog.currentIndex]
                elide: Text.ElideRight
                MouseArea {
                    anchors.fill: parent
                    enabled: passportDialog.currentIndex < 4 && passportDialog.documents.length > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var p = passportDialog
                        var terms = p.thematicAvailable ? p.fragments[p.currentIndex].slice()
                            : UavCatalog.sectionTerms(p.passport.modelId,p.currentIndex)
                        p.openSource(p.documents[0].url,terms)
                    }
                }
                color: root.muted
                font.pixelSize: 14
                ToolTip.visible: infoHover.hovered
                ToolTip.text: passportDialog.passport ? "Справочные данные — не допуск к полёту.\n" + passportDialog.passport.notes + "\nНе подтверждено: " + passportDialog.passport.unresolved.join(", ") + "\nИсточник: " + passportDialog.passport.sourceReference : ""
                HoverHandler { id: infoHover }
            }
        }
        }
    }
    Dialog {
        id: sourceDialog
        parent: root
        anchors.centerIn: parent
        width: Math.min(root.width - 24, 1100)
        height: Math.min(root.height - 24, 800)
        modal: true
        title: documentTitle
        property string documentTitle: ""
        property string documentUrl: ""
        standardButtons: Dialog.Close
        property var terms: []
        property int termIndex: 0
        property int attempts: 0
        property string searchStatus: ""
        property bool searching: false
        signal requestSearch()
        onOpened: {
            termIndex = 0
            attempts = 0
            searchStatus = "Загрузка оригинала…"
        }
        onClosed: searching = false
        contentItem: Column {
            spacing: 6
            Row {
                width: parent.width
                spacing: 8
                Button {
                    text: "Следующий фрагмент"
                    enabled: sourceDialog.terms.length > 1 && !sourceDialog.searching
                    onClicked: {
                        sourceDialog.termIndex = (sourceDialog.termIndex + 1) % sourceDialog.terms.length
                        sourceDialog.attempts = 0
                        sourceDialog.searchStatus = "Поиск…"
                        sourceDialog.requestSearch()
                    }
                }
                Text {
                    width: parent.width - 200
                    color: root.fg
                    wrapMode: Text.Wrap
                    text: sourceDialog.searchStatus
                    maximumLineCount: 2; elide: Text.ElideRight
                }
            }
            Loader {
                width: parent.width
                height: Math.max(0, parent.height - 55)
                active: sourceDialog.visible
                sourceComponent: Component {
                    WebEngineView {
                        id: originalDocument
                        Connections {
                            target: sourceDialog
                            function onRequestSearch() { searchTimer.restart() }
                        }
                        url: sourceDialog.documentUrl
                        onLoadingChanged: function(request) {
                            if (request.status === WebEngineView.LoadSucceededStatus) {
                                sourceDialog.attempts = 0
                                searchTimer.restart()
                            } else if (request.status === WebEngineView.LoadFailedStatus) {
                                searchTimer.stop()
                                sourceDialog.searchStatus = "Не удалось загрузить оригинал"
                            }
                        }
                        Timer {
                            id: searchTimer
                            interval: 750
                            repeat: false
                            onRunningChanged: sourceDialog.searching = running
                            onTriggered: {
                                if (!sourceDialog.visible || !sourceDialog.terms.length) return
                                var term = sourceDialog.terms[sourceDialog.termIndex]
                                if (!term) return
                                var script = "(function(t){function norm(v){return v.replace(/\\s+/g,' ').trim().replace(/\\s*\\[\\d+\\]$/,'');}var nodes=Array.from(document.querySelectorAll('body *')).filter(function(e){return e.getClientRects().length>0&&getComputedStyle(e).visibility==='visible'&&(e.children.length===0||/^(H[1-6]|DT|TH|LI)$/.test(e.tagName));});function matches(e,n){return n.some(function(x){return norm(e.textContent).toLowerCase()===norm(x).toLowerCase();});}var hits=nodes.filter(function(e,i){if(!matches(e,t.names))return false;if(t.after&&!nodes.slice(0,i).some(function(x){return matches(x,t.after);}))return false;if(t.before&&!nodes.slice(i+1).some(function(x){return matches(x,t.before);}))return false;return true;});hits=hits.filter(function(e){return !hits.some(function(other){return e!==other&&e.contains(other);});});if(!hits.length&&!t.after&&!t.before){var candidates=nodes.filter(function(e){var text=norm(e.textContent).toLowerCase();return text.length<120&&t.names.some(function(name){return text.includes(norm(name).toLowerCase());});});if(candidates.length===1)hits=candidates;}if(hits.length!==1)return false;document.querySelectorAll('[data-bluesky-source]').forEach(function(e){e.style.outline=e.getAttribute('data-bluesky-source');e.removeAttribute('data-bluesky-source');});var e=hits[0];e.setAttribute('data-bluesky-source',e.style.outline);e.style.outline='2px solid #08B9F2';e.scrollIntoView({block:'center'});return true;})" + "(" + JSON.stringify(term) + ")"
                                originalDocument.runJavaScript(script, function(found) {
                                    if (!sourceDialog.visible) return
                                    if (found === true) {
                                        sourceDialog.searchStatus = term.names[0]
                                    } else if (++sourceDialog.attempts < 6) {
                                        searchTimer.restart()
                                    } else {
                                        if (sourceDialog.termIndex + 1 < sourceDialog.terms.length) {
                                            sourceDialog.termIndex++
                                            sourceDialog.attempts = 0
                                            searchTimer.restart()
                                        } else sourceDialog.searchStatus = "Раздел не найден · " + term.names[0]
                                    }
                                })
                            }
                        }
                    }
                }
                id: sourceLoader
            }
        }
        background: Rectangle { color: root.card; radius: 7; border.color: root.line }
    }

}
