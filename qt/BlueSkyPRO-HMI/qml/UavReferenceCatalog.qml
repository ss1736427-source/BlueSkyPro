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

    Dialog {
        id: passportDialog
        property var passport: null
        property var sections: ["mass", "motion", "environment", "energy", "equipment"]
        property var sectionNames: ["Масса", "Динамика", "Допустимые условия", "Энергия", "Оборудование"]
        parent: root
        anchors.centerIn: parent
        width: Math.min(root.width - 32, 760)
        height: Math.min(root.height - 32, 640)
        modal: true
        title: passport ? passport.manufacturer + " " + passport.model : ""
        standardButtons: Dialog.Close
        onOpened: sectionTabs.currentIndex = 0
        contentItem: Column {
            spacing: 10
            Text { width: parent.width; text: "REFERENCE ONLY — не допуск к полёту"; color: root.amber; wrapMode: Text.Wrap }
            TabBar {
                id: sectionTabs
                width: parent.width
                Repeater {
                    model: passportDialog.sectionNames
                    TabButton { required property string modelData; text: modelData }
                }
            }
            ScrollView {
                width: parent.width
                height: Math.max(40, parent.height - sectionTabs.height - 85)
                contentWidth: availableWidth
                clip: true
                Column {
                    width: parent.width
                    spacing: 8
                    Repeater {
                        model: passportDialog.passport ? Object.keys(passportDialog.passport[passportDialog.sections[sectionTabs.currentIndex]] || {}) : []
                        delegate: Text {
                            required property string modelData
                            readonly property var field: passportDialog.passport[passportDialog.sections[sectionTabs.currentIndex]][modelData]
                            width: parent.width
                            wrapMode: Text.Wrap
                            color: field && field.evidence === "UNKNOWN" ? root.amber : root.fg
                            text: modelData + ": " + (field && field.value !== null ? String(field.value) : "UNKNOWN")
                        }
                    }
                    Row {
                        width: parent.width
                        spacing: 10
                        readonly property bool thematicAvailable: passportDialog.passport
                            && passportDialog.passport.modelId === "DJI-MAVIC-3E"
                        readonly property var fragments: [
                            ["Weight (with propellers, without accessories)", "Max Takeoff Weight"],
                            ["Max Ascent Speed", "Max Descent Speed", "Max Horizontal Speed"],
                            ["Max Wind Speed Resistance", "Max Takeoff Altitude", "Operating Temperature"],
                            ["Max Flight Time (no wind)", "Standard Voltage"],
                            ["Wide Camera", "RTK Module"]
                        ]
                        id: sourceRow
                        Text {
                            width: parent.width - originalLink.width - 10
                            wrapMode: Text.Wrap
                            color: root.muted
                            text: !passportDialog.passport ? "" : sourceRow.thematicAvailable
                                ? "DJI Mavic 3 Enterprise — Specs"
                                : "Тематическая привязка источника не проверена: " + passportDialog.passport.sourceReference
                        }
                        Text {
                            id: originalLink
                            visible: sourceRow.thematicAvailable
                            text: "Оригинал"
                            color: root.cyan
                            font.underline: true
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    sourceDialog.terms = sourceRow.fragments[sectionTabs.currentIndex].slice()
                                    sourceDialog.open()
                                }
                            }
                        }
                    }
                    Text { width: parent.width; wrapMode: Text.Wrap; color: root.muted; text: passportDialog.passport ? passportDialog.passport.notes : "" }
                    Text { width: parent.width; wrapMode: Text.Wrap; color: root.amber; text: passportDialog.passport ? "Не подтверждено: " + passportDialog.passport.unresolved.join(", ") : "" }
                }
            }
        }
        background: Rectangle { color: root.card; radius: 7; border.color: root.line }
    }
    Dialog {
        id: sourceDialog
        parent: root
        anchors.centerIn: parent
        width: Math.min(root.width - 24, 1100)
        height: Math.min(root.height - 24, 800)
        modal: true
        title: "DJI Mavic 3 Enterprise — Specs"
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
                        url: "https://enterprise.dji.com/mavic-3-enterprise/specs"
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
                                var script = "(function(){var t=" + JSON.stringify(term) + ";var a=Array.from(document.querySelectorAll('body *')).filter(function(e){return e.children.length===0 && e.textContent.trim()===t && e.getClientRects().length>0;});if(a.length!==1)return false;var e=a[0];e.scrollIntoView({block:'center'});e.style.outline='2px solid #08B9F2';return true;})()"
                                originalDocument.runJavaScript(script, function(found) {
                                    if (!sourceDialog.visible) return
                                    if (found === true) {
                                        sourceDialog.searchStatus = term
                                    } else if (++sourceDialog.attempts < 12) {
                                        searchTimer.restart()
                                    } else {
                                        sourceDialog.searchStatus = "Точный фрагмент не найден: " + term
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
