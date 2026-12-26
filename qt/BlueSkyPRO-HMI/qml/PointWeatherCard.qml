import QtQuick
import QtQuick.Controls.Basic

Column {
    id: card
    spacing: 8
    property bool administratorStyle: false
    property var service: null
    property bool mapModeAvailable: false
    property bool manualMode: false
    property bool monitorEnabled: false
    property var mapCenter: null
    readonly property bool automatic: mapModeAvailable && !manualMode
    readonly property string centerKey: automatic && mapCenter
        && Number.isFinite(mapCenter.latitude) && Math.abs(mapCenter.latitude) <= 90
        && Number.isFinite(mapCenter.longitude) && Math.abs(mapCenter.longitude) <= 180
        ? mapCenter.latitude.toFixed(5) + "," + mapCenter.longitude.toFixed(5) : ""
    property bool externalInputs: false
    property string latitudeText: latitudeField.text
    property string longitudeText: longitudeField.text
    property string inputError: ""
    readonly property string status: service ? service.state : "UNAVAILABLE"
    readonly property var dataPoint: service ? service.result : ({})
    readonly property bool ready: status === "READY" && (!automatic || matchesCenter(centerKey))
    readonly property bool busy: status === "LOADING"
    readonly property color accent: card.administratorStyle ? Theme.adminAccent : "#4DD8FF"
    readonly property color muted: card.administratorStyle ? Theme.adminMuted : "#A5B9CB"
    readonly property color ink: card.administratorStyle ? Theme.adminText : "#EDF6FF"
    readonly property string summary: ready ? metric("temperatureC", " °C") + "  ·  "
                                              + metric("windSpeedMps", " м/с")
        : busy ? "Загрузка…" : status === "STALE" ? "Устарело"
        : status === "ERROR" ? "Ошибка" : automatic ? (centerKey ? "Обновление…" : "Ждём карту") : "Запросить"

    function formatCoordinates(point) {
        if (!point || !Number.isFinite(point.latitude) || !Number.isFinite(point.longitude))
            return "—"
        const lat = point.latitude
        const lon = point.longitude
        return Math.abs(lat).toFixed(5) + "°\u00a0" + (lat < 0 ? "S" : "N")
             + "   " + Math.abs(lon).toFixed(5) + "°\u00a0" + (lon < 0 ? "W" : "E")
    }

    function metric(key, unit, decimals = 1) {
        const n = dataPoint[key]
        return Number.isFinite(n) ? n.toFixed(decimals) + unit : "—"
    }
    function formatVisibility(meters) {
        if (!Number.isFinite(meters) || meters < 0) return "—"
        return meters > 10000 ? "9999" : meters.toFixed(0) + " м"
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
    function matchesCenter(key) {
        return key.length > 0 && Number.isFinite(dataPoint.latitude) && Number.isFinite(dataPoint.longitude)
                && key === dataPoint.latitude.toFixed(5) + "," + dataPoint.longitude.toFixed(5)
    }

    function syncCenter() {
        refresh.stop()
        if (!automatic || !service) return
        if (!centerKey || !monitorEnabled) {
            if (busy || !centerKey) service.clear()
            return
        }
        if (service.state === "READY" && matchesCenter(centerKey)) return
        // Cancel an obsolete transfer before waiting for the camera to settle.
        service.clear()
        refresh.interval = 650
        refresh.restart()
    }
    onCenterKeyChanged: syncCenter()
    onMonitorEnabledChanged: syncCenter()
    onServiceChanged: if (service) Qt.callLater(syncCenter)
    onStatusChanged: {
        if (!automatic || !monitorEnabled || !centerKey) return
        if (status === "STALE" || status === "ERROR") {
            refresh.interval = status === "STALE" ? 15000 : 60000
            refresh.restart()
        }
    }
    Timer {
        id: refresh
        repeat: false
        onTriggered: {
            if (!card.automatic || !card.monitorEnabled || !card.centerKey || !card.service) return
            const parts = card.centerKey.split(",")
            card.service.request(Number(parts[0]), Number(parts[1]))
        }
    }

    component LabelText: Text {
        width: parent.width
        wrapMode: Text.Wrap
        textFormat: Text.PlainText
        font.family: "Roboto"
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
            radius: 4; color: card.administratorStyle ? Theme.adminField : "#06111D"
            border.color: parent.activeFocus ? card.accent : card.administratorStyle ? Theme.adminLine : "#35536A"
        }
        onTextEdited: card.resetPoint()
        onAccepted: card.fetchPoint()
    }

    LabelText { text: card.automatic ? "ПОГОДА · ЦЕНТР КАРТЫ" : "ПОГОДА В ТОЧКЕ"; color: card.accent; font.bold: false }
    LabelText {
        visible: card.automatic
        text: !card.centerKey ? "Ожидание центра карты…"
              : card.formatCoordinates(card.mapCenter)
        color: card.ink
        font.pixelSize: 12
    }
    Row {
        width: parent.width; spacing: 6
        visible: !card.externalInputs && !card.automatic
        PositionInput { id: latitudeField; placeholderText: "Широта, °" }
        PositionInput { id: longitudeField; placeholderText: "Долгота, °" }
    }
    LabelText {
        visible: card.mapModeAvailable
        text: card.automatic ? "Ввести координаты вручную" : "Следовать за центром карты"
        color: card.accent
        font.underline: true
        height: 20
        verticalAlignment: Text.AlignVCenter
        MouseArea {
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: {
                card.resetPoint()
                card.manualMode = !card.manualMode
            }
        }
    }
    Rectangle {
        visible: !card.automatic
        width: parent.width; height: 32; radius: 4
        color: card.administratorStyle ? (fetchArea.containsMouse ? Theme.adminHover : Theme.adminSelected) : (fetchArea.containsMouse ? "#21475B" : "#113449")
        border.color: card.accent
        opacity: card.service ? 1 : 0.5
        Text {
            anchors.centerIn: parent; font.pixelSize: 12; font.bold: false; color: card.accent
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
              : card.busy ? "Запрос данных…"
              : card.status === "STALE" ? (card.automatic ? "Обновляем прогноз…" : "Срок данных истёк. Повторите запрос.")
              : card.status === "ERROR" ? card.service.lastError + (card.automatic ? " · Повтор через минуту" : "") : "")
        visible: text.length > 0
        color: card.busy ? card.muted : "#FFD166"
    }
    Column {
        width: parent.width; spacing: 5
        visible: card.ready
        LabelText {
            text: card.ready ? String(card.dataPoint.validUtc).slice(0, 16).replace("T", "  ") + " UTC" : ""
            color: card.ink; font.bold: false; font.pixelSize: 12
        }
        LabelText { visible: !card.automatic; text: card.formatCoordinates(card.dataPoint) }
        Repeater {
            model: [
                ["Температура, 2 м", card.metric("temperatureC", " °C")],
                ["Ветер, 10 м", card.metric("windSpeedMps", " м/с")],
                ["Откуда дует", card.metric("windDirectionDeg", "°", 0)],
                ["Порывы", card.metric("windGustMps", " м/с")],
                ["Видимость", card.formatVisibility(card.dataPoint.visibilityM)],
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
