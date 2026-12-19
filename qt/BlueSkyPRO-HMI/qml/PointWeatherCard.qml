import QtQuick
import QtQuick.Controls.Basic

Column {
    id: card
    spacing: 8
    property var service: null
    property var readMapCenter: null
    property bool externalInputs: false
    property string latitudeText: latitudeField.text
    property string longitudeText: longitudeField.text
    property string inputError: ""
    readonly property string status: service ? service.state : "UNAVAILABLE"
    readonly property var dataPoint: service ? service.result : ({})
    readonly property bool ready: status === "READY"
    readonly property bool busy: status === "LOADING"
    readonly property color accent: "#4DD8FF"
    readonly property color muted: "#A5B9CB"
    readonly property color ink: "#EDF6FF"
    readonly property string summary: ready ? metric("temperatureC", " °C") + "  ·  "
                                              + metric("windSpeedMps", " м/с")
        : busy ? "Загрузка…" : status === "STALE" ? "Устарело"
        : status === "ERROR" ? "Ошибка" : "Запросить"

    function metric(key, unit, decimals = 1) {
        const n = dataPoint[key]
        return Number.isFinite(n) ? n.toFixed(decimals) + unit : "—"
    }
    function coordinate(text, limit) {
        const value = text.trim().replace(",", ".")
        if (!/^[+-]?(?:\d+(?:\.\d*)?|\.\d+)$/.test(value)) return NaN
        const n = Number(value)
        return Math.abs(n) <= limit ? n : NaN
    }
    function resetPoint() {
        inputError = ""
        if (service) service.clear()
    }
    function fetchPoint() {
        const lat = coordinate(latitudeText, 90)
        const lon = coordinate(longitudeText, 180)
        if (!Number.isFinite(lat) || !Number.isFinite(lon)) {
            resetPoint()
            inputError = "Широта от −90 до 90°, долгота от −180 до 180°."
            return
        }
        inputError = ""
        if (service) service.request(lat, lon)
    }
    function useCenter() {
        readMapCenter(function(point) {
            if (!point || !Number.isFinite(point.latitude) || !Number.isFinite(point.longitude)) {
                card.inputError = "Центр карты недоступен. Введите координаты вручную."
                return
            }
            card.resetPoint()
            latitudeField.text = point.latitude.toFixed(5)
            longitudeField.text = point.longitude.toFixed(5)
        })
    }

    component LabelText: Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        font.family: "B612"
        font.pixelSize: 11
        color: card.muted
    }
    component PositionInput: TextField {
        width: (parent.width - 6) / 2
        height: 32
        padding: 6
        font.pixelSize: 12
        color: card.ink
        placeholderTextColor: card.muted
        selectByMouse: true
        maximumLength: 16
        background: Rectangle {
            radius: 4; color: "#06111D"
            border.color: parent.activeFocus ? card.accent : "#35536A"
        }
        onTextEdited: card.resetPoint()
        onAccepted: card.fetchPoint()
    }

    LabelText { text: "ПОГОДА В ТОЧКЕ"; color: card.accent; font.bold: true }
    Row {
        width: parent.width; spacing: 6
        visible: !card.externalInputs
        PositionInput { id: latitudeField; placeholderText: "Широта, °" }
        PositionInput { id: longitudeField; placeholderText: "Долгота, °" }
    }
    LabelText {
        visible: !!card.readMapCenter
        text: "Взять центр карты"
        color: card.accent
        font.underline: true
        height: 20
        verticalAlignment: Text.AlignVCenter
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.useCenter() }
    }
    Rectangle {
        width: parent.width; height: 32; radius: 4
        color: fetchArea.containsMouse ? "#21475B" : "#113449"
        border.color: card.accent
        opacity: card.service ? 1 : 0.5
        Text {
            anchors.centerIn: parent; font.pixelSize: 12; font.bold: true; color: card.accent
            text: card.busy ? "Отменить запрос" : card.ready ? "Обновить" : "Получить погоду"
        }
        MouseArea {
            id: fetchArea; anchors.fill: parent; hoverEnabled: true
            enabled: !!card.service; cursorShape: Qt.PointingHandCursor
            onClicked: card.busy ? card.resetPoint() : card.fetchPoint()
        }
    }
    LabelText {
        text: card.inputError || (!card.service ? "Сервис недоступен"
              : card.busy ? "Запрос данных…" : card.status === "STALE" ? "Срок данных истёк. Повторите запрос."
              : card.status === "ERROR" ? card.service.lastError : "")
        visible: text.length > 0
        color: card.busy ? card.muted : "#FFD166"
    }
    Column {
        width: parent.width; spacing: 5
        visible: card.ready
        LabelText {
            text: card.ready ? String(card.dataPoint.validUtc).slice(0, 16).replace("T", "  ") + " UTC" : ""
            color: card.ink; font.bold: true; font.pixelSize: 12
        }
        LabelText { text: card.metric("latitude", "°", 5) + "   " + card.metric("longitude", "°", 5) }
        Repeater {
            model: [
                ["Температура, 2 м", card.metric("temperatureC", " °C")],
                ["Ветер, 10 м", card.metric("windSpeedMps", " м/с")],
                ["Откуда дует", card.metric("windDirectionDeg", "°", 0)],
                ["Порывы", card.metric("windGustMps", " м/с")],
                ["Видимость", card.metric("visibilityM", " м", 0)],
                ["Облачность", card.metric("cloudCoverPct", " %", 0)],
                ["Влажность", card.metric("humidityPct", " %", 0)],
                ["Осадки за 15 мин", card.metric("precipitationMm", " мм", 2)],
                ["Давление MSL", card.metric("pressureHpa", " гПа")]
            ]
            delegate: Row {
                required property var modelData
                width: parent.width
                LabelText { width: parent.width - 87; text: modelData[0] }
                LabelText { width: 87; text: modelData[1]; color: card.ink; horizontalAlignment: Text.AlignRight }
            }
        }
    }
    LabelText {
        textFormat: Text.StyledText
        text: "<a href='https://open-meteo.com/'>Open-Meteo</a> · модельные данные для справки. Только некоммерческое использование."
        linkColor: card.accent
        onLinkActivated: link => Qt.openUrlExternally(link)
        font.pixelSize: 10
    }
}
