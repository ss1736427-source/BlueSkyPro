import QtQuick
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
    readonly property var visibleModels: selectedType ? UavCatalog.modelsForType(selectedType.id) : modelRecords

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
                    width: Math.max(82, (parent.width - (root.typeRecords.length - 1) * 6) / root.typeRecords.length)
                    height: 34; radius: 4
                    color: root.selectedTypeIndex === index ? "#07517A" : root.card
                    border.color: root.selectedTypeIndex === index ? root.cyan : root.line
                    Text {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        text: modelData.name
                        color: root.fg
                        font.pixelSize: 9
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { root.selectedTypeIndex = index; root.selectedModelIndex = -1 } }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: Math.min(140, typeInfo.implicitHeight + 24)
            radius: 7; color: root.card; border.color: root.line
            Column {
                id: typeInfo
                anchors.fill: parent; anchors.margins: 12; spacing: 6
                Text { text: root.selectedType ? root.selectedType.id + "  /  " + root.selectedType.nameEn : ""; color: root.cyan; font.pixelSize: 10; font.bold: false }
                Text { width: parent.width; text: root.selectedType ? root.selectedType.description : ""; color: root.fg; font.pixelSize: 12; wrapMode: Text.Wrap }
                Text { width: parent.width; text: root.selectedType ? "Возможности: " + root.selectedType.capabilities.join(" · ") : ""; color: root.muted; font.pixelSize: 10; wrapMode: Text.Wrap }
                Text { width: parent.width; text: root.selectedType ? "Условия планирования: " + root.selectedType.planningNotes : ""; color: root.amber; font.pixelSize: 10; wrapMode: Text.Wrap }
            }
        }

        Row {
            width: parent.width
            Text { text: "МОДЕЛИ В СПРАВОЧНИКЕ"; color: root.cyan; font.pixelSize: 11; font.bold: false }
            Item { width: Math.max(0, parent.width - 250); height: 1 }
            Text { text: root.visibleModels.length + " записей"; color: root.muted; font.pixelSize: 10 }
        }

        Flickable {
            width: parent.width
            height: Math.max(120, parent.height - 270)
            clip: true
            contentWidth: width
            contentHeight: modelColumn.implicitHeight
            Column {
                id: modelColumn
                width: parent.width
                spacing: 7
                Repeater {
                    model: root.visibleModels
                    delegate: Rectangle {
                        required property var modelData
                        width: modelColumn.width
                        height: modelInfo.implicitHeight + 20
                        radius: 6; color: root.card; border.color: modelClick.containsMouse ? root.cyan : root.line
                        MouseArea {
                            id: modelClick
                            anchors.fill: parent
                            z: 1
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                passportDialog.passport = UavCatalog.passportCard(modelData.id)
                                if (passportDialog.passport) passportDialog.open()
                            }
                        }
                        Column {
                            id: modelInfo
                            anchors.fill: parent; anchors.margins: 10; spacing: 5
                            Row {
                                width: parent.width
                                Text { text: modelData.manufacturer + (modelData.manufacturerCountry === "RU" ? " · РФ" : "") + "  " + modelData.model; color: root.fg; font.pixelSize: 13; font.bold: false }
                                Item { width: Math.max(0, parent.width - 300); height: 1 }
                                Text { text: modelData.qualification; color: root.amber; font.pixelSize: 9 }
                            }
                            Text {
                                width: parent.width
                                color: root.muted; font.pixelSize: 10; wrapMode: Text.Wrap
                                text: modelData.category
                                    + (modelData.mtowKg !== undefined && modelData.mtowKg !== null ? "  ·  MTOW " + modelData.mtowKg + " кг" : "")
                                    + (modelData.maxSpeedMps !== undefined ? "  ·  Vmax " + modelData.maxSpeedMps + " м/с" : "")
                                    + (modelData.maxFlightTimeMin !== undefined ? "  ·  до " + modelData.maxFlightTimeMin + " мин (тест)" : "")
                            }
                            Text {
                                width: parent.width
                                color: root.fg; font.pixelSize: 10; wrapMode: Text.Wrap
                                text: "Оборудование: " + (modelData.payload || "не определено")
                                    + (modelData.battery ? "  ·  АКБ: " + modelData.battery : "")
                            }
                            Text { width: parent.width; text: "Примечание: " + modelData.note; color: root.amber; font.pixelSize: 10; wrapMode: Text.Wrap }
                            Text { width: parent.width; text: "Источник: " + modelData.source; color: root.cyan; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { width: parent.width; text: "Неизвестно / не подтверждено: " + modelData.unknowns.join(", "); color: root.muted; font.pixelSize: 9; wrapMode: Text.Wrap }
                        }
                    }
                }
            }
        }
    }

    Popup {
        id: passportDialog
        property var passport: null
        property int currentIndex: 0
        property var sections: ["mass", "motion", "environment", "energy", "equipment"]
        property var sectionNames: ["Масса", "Динамика", "Допустимые условия", "Энергия", "Оборудование"]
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
        parent: root
        anchors.centerIn: parent
        width: Math.min(root.width - 24, 920)
        height: Math.min(root.height - 24, 490)
        modal: true
        padding: 16
        onOpened: currentIndex = 0
        contentItem: Column {
            spacing: 12
            Row {
                id: passportHeader
                width: parent.width
                height: 76
                spacing: 12
                Column {
                    width: Math.max(0, parent.width - originalLink.width - modelIcon.width - closePassport.width - 36)
                    spacing: 5
                    Text {
                        width: parent.width
                        text: passportDialog.passport ? passportDialog.passport.manufacturer + " " + passportDialog.passport.model : ""
                        color: root.fg; font.pixelSize: 20; font.bold: true; elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: passportDialog.passport ? "MTOW  " + passportDialog.displayValue("mtowKg",passportDialog.passport.mass.mtowKg) + "    ·    Полёт (тест)  " + passportDialog.displayValue("maxFlightTimeMin",passportDialog.passport.energy.maxFlightTimeMin) + "    ·    Ветер  " + passportDialog.displayValue("maxWindMps",passportDialog.passport.environment.maxWindMps) : ""
                        color: root.cyan; font.pixelSize: 12; wrapMode: Text.Wrap
                    }
                }
                Text {
                    id: originalLink
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Оригинал ↗"
                    color: passportDialog.thematicAvailable ? root.cyan : root.muted
                    font.pixelSize: 13
                    MouseArea {
                        anchors.fill: parent
                        enabled: passportDialog.thematicAvailable
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            sourceDialog.documentUrl = passportDialog.passport.modelId === "DJI-M350-RTK" ? "https://enterprise.dji.com/matrice-350-rtk/specs" : "https://enterprise.dji.com/mavic-3-enterprise/specs"
                            sourceDialog.documentTitle = passportDialog.passport.model + " — Specs"
                            sourceDialog.terms = passportDialog.fragments[passportDialog.currentIndex].slice()
                            sourceDialog.open()
                        }
                    }
                    ToolTip.visible: sourceHover.hovered
                    ToolTip.text: passportDialog.thematicAvailable ? "DJI Mavic 3 Enterprise Series — Specs" : "Тематическая привязка не проверена"
                    HoverHandler { id: sourceHover }
                }
                Image {
                    id: modelIcon
                    width: 60; height: 48
                    anchors.verticalCenter: parent.verticalCenter
                    fillMode: Image.PreserveAspectFit
                    source: passportDialog.passport && passportDialog.passport.motionClass === "FIXED_WING" ? "assets/uav_fixed_wing.svg" : passportDialog.passport && passportDialog.passport.motionClass === "VTOL" ? "assets/uav_vtol.svg" : "assets/uav_multirotor.svg"
                }
                Text {
                    id: closePassport
                    anchors.verticalCenter: parent.verticalCenter
                    text: "×"; color: root.muted; font.pixelSize: 24
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: passportDialog.close() }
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
                            height: Math.max(0,(parent.height - 24)/5)
                            radius: 5
                            color: passportDialog.currentIndex === index ? "#124761" : root.card
                            Text { anchors.fill: parent; anchors.margins: 8; verticalAlignment: Text.AlignVCenter; wrapMode: Text.Wrap; color: root.fg; text: ["⚖", "◴", "≋", "ϟ", "▣"][index] + "   " + modelData; font.pixelSize: 13 }
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: passportDialog.currentIndex = index }
                        }
                    }
                }
                Grid {
                    width: parent.width - Math.floor(parent.width * 0.28) - 12
                    height: parent.height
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
            Text {
                id: passportInfo
                width: parent.width
                text: "ⓘ"
                color: root.muted
                font.pixelSize: 14
                ToolTip.visible: infoHover.hovered
                ToolTip.text: passportDialog.passport ? "Справочные данные — не допуск к полёту.\n" + passportDialog.passport.notes + "\nНе подтверждено: " + passportDialog.passport.unresolved.join(", ") + "\nИсточник: " + passportDialog.passport.sourceReference : ""
                HoverHandler { id: infoHover }
            }
        }
        background: Rectangle { color: "#0B1B29"; radius: 7; border.color: root.line }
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
                                var script = "(function(t){function norm(v){return v.replace(/\\s+/g,' ').trim().replace(/\\s*\\[\\d+\\]$/,'');}var nodes=Array.from(document.querySelectorAll('body *')).filter(function(e){return e.getClientRects().length>0&&getComputedStyle(e).visibility==='visible'&&e.children.length===0;});function matches(e,n){return n.some(function(x){return norm(e.textContent)===norm(x);});}var hits=nodes.filter(function(e,i){if(!matches(e,t.names))return false;if(t.after&&!nodes.slice(0,i).some(function(x){return matches(x,t.after);}))return false;if(t.before&&!nodes.slice(i+1).some(function(x){return matches(x,t.before);}))return false;return true;});if(hits.length!==1)return false;document.querySelectorAll('[data-bluesky-source]').forEach(function(e){e.style.outline=e.getAttribute('data-bluesky-source');e.removeAttribute('data-bluesky-source');});var e=hits[0];e.setAttribute('data-bluesky-source',e.style.outline);e.style.outline='2px solid #08B9F2';e.scrollIntoView({block:'center'});return true;})" + "(" + JSON.stringify(term) + ")"
                                originalDocument.runJavaScript(script, function(found) {
                                    if (!sourceDialog.visible) return
                                    if (found === true) {
                                        sourceDialog.searchStatus = term.names[0]
                                    } else if (++sourceDialog.attempts < 12) {
                                        searchTimer.restart()
                                    } else {
                                        sourceDialog.searchStatus = "Точный фрагмент не найден: " + term.names[0]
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
