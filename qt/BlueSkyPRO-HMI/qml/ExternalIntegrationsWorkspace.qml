import QtQuick
import QtQuick.Controls

Item {
    id: root
    property string selectedKind: ""
    property int wizardStep: 0
    property string endpointText: "https://api-staging.cgifederal-aim.com/nmsapi/v1"
    property string faaClientIdText: ""
    property string faaClientSecretText: ""
    property bool faaNmsMode: false
    property bool faaCredentialsSaved: false
    property string keyText: ""
    property string endpointCheck: ""
    property string wizardMessage: ""
    property string wizardState: "idle"
    property bool notamSourceConfigured: false
    property string notamSourceStatus: "Требуется настройка источника"
    property bool showTechnicalConsole: false
    readonly property var windProbe: typeof adminWindAvailability !== "undefined" ? adminWindAvailability : null
    readonly property bool checkingWind: windProbe && windProbe.state === "CHECKING_NOMADS"
    property string windReport: ""
    property bool windListingFound: false

    // A diagnostic checks only the public file listing, never the mission request.
    function checkWindSource() {
        if (!windProbe || checkingWind) return
        windReport = ""
        windListingFound = false
        const start = Date.now()
        const utc = ms => new Date(ms).toISOString().slice(0, 19) + "Z"
        if (!windProbe.checkMissionForecast(utc(start), utc(start + 3600000), 2))
            windReport = windProbe.lastError
    }

    Connections {
        target: root.windProbe
        function onPlanReady(plan) {
            root.windListingFound = true
            root.windReport = "Файлы на ближайший час найдены. Выпуск " + plan.selected_cycle_utc
                + "\nКаталог проверен " + plan.availability_checked_at_utc
        }
        function onCheckFailed(reason, diagnostics) {
            root.windListingFound = false
            root.windReport = reason
        }
    }
    readonly property color bg: Theme.adminBackgroundBottom
    readonly property color card: Theme.adminCard
    readonly property color line: Theme.adminLine
    readonly property color fg: Theme.adminText
    readonly property color muted: Theme.adminMuted
    readonly property color cyan: Theme.adminAccent
    readonly property color amber: Theme.adminAmber
    readonly property color green: Theme.adminGreen
    readonly property color red: "#F28B82"

    function refreshFaaCredentialsSaved() {
        faaCredentialsSaved = legacyConsole && legacyConsole.credentialVaultAvailable()
                && credentialVault.hasSecret("faa_nms_client_id")
                && credentialVault.hasSecret("faa_nms_client_secret")
    }

    function chooseSource(kind) {
        selectedKind = kind
        wizardStep = 0
        wizardMessage = ""
        wizardState = "idle"
        showTechnicalConsole = kind !== "notam" && kind !== "weather"
        if (typeof adminPointWeather !== "undefined") adminPointWeather.clear()
        faaNmsMode = false
        faaClientIdText = ""
        faaClientSecretText = ""
        refreshFaaCredentialsSaved()
    }
    function validateEndpoint() {
        var value = endpointText.trim()
        if (!(value.indexOf("https://") === 0 || value.indexOf("http://") === 0)) {
            wizardState = "error"
            wizardMessage = "Адрес должен начинаться с https:// или http://."
            return
        }
        if (value.indexOf(" ") >= 0 || value.length < 12) {
            wizardState = "error"
            wizardMessage = "Проверьте адрес: он выглядит неполным или содержит пробелы."
            return
        }
        endpointText = value.replace(/\/+$/, "")
        endpointCheck = endpointText
        faaNmsMode = endpointText.indexOf("cgifederal-aim.com") >= 0
                || endpointText.indexOf("api-nms.aim.faa.gov") >= 0
        refreshFaaCredentialsSaved()
        wizardState = "accepted"
        wizardMessage = "Формат адреса принят. Это ещё не подтверждает доступность источника."
        wizardStep = 1
    }
    function runNotamTest() {
        if (!legacyConsole) return
        wizardStep = 2
        wizardState = "testing"
        wizardMessage = ""
        if (faaNmsMode) {
            if (endpointText.indexOf("api-staging.cgifederal-aim.com") >= 0) {
                faaNmsClient.environment = "STAGING"
            } else if (endpointText.indexOf("api-fit.cgifederal-aim.com") >= 0) {
                faaNmsClient.environment = "FIT"
            } else {
                wizardState = "error"
                wizardMessage = "Этот адрес FAA NMS не включён в тестовый клиент. Используйте выданный FAA адрес STAGING или FIT; Production не проверяется этим мастером."
                wizardStep = 1
                return
            }
            if (faaClientIdText.trim().length > 0 || faaClientSecretText.length > 0) {
                legacyConsole.faaClientIdInput = faaClientIdText
                legacyConsole.faaClientSecretInput = faaClientSecretText
                legacyConsole.saveFaaNmsCredentials()
                refreshFaaCredentialsSaved()
                if (!faaCredentialsSaved || legacyConsole.faaNmsMessage.indexOf("saved separately") < 0) {
                    wizardState = "error"
                    wizardMessage = legacyConsole.faaNmsMessage
                    wizardStep = 1
                    return
                }
                faaClientIdText = ""
                faaClientSecretText = ""
            } else {
                refreshFaaCredentialsSaved()
                if (!faaCredentialsSaved) {
                wizardState = "error"
                wizardMessage = "Введите Client ID и Client Secret. Оба значения обязательны."
                wizardStep = 1
                return
                }
            }
            wizardMessage = "Выполняется OAuth-аутентификация FAA NMS и проверка ping…"
            faaNmsClient.testConnection()
            wizardState = "result"
            return
        }
        legacyConsole.notamBaseUrl = endpointText
        if (keyText.trim().length > 0) {
            legacyConsole.notamApiKey = keyText
            legacyConsole.saveProviderSecret("notam")
            keyText = ""
        } else if (!legacyConsole.credentialVaultAvailable()
                   || !credentialVault.hasSecret("notam")) {
            wizardState = "error"
            wizardMessage = "Для проверки NOTAC нужен токен. Введите ключ или сначала сохраните его в системном хранилище."
            wizardStep = 1
            return
        } else {
            legacyConsole.notamApiKey = ""
        }
        wizardMessage = "Проверяем авторизацию и ответ NOTAC API…"
        legacyConsole.requestNotamApiTest()
        wizardState = "result"
    }

    Rectangle { anchors.fill: parent; color: "transparent" }
    IntegrationConsole { administratorStyle: true; id: legacyConsole; visible: false; width: 1; height: 1 }
    Connections {
        target: typeof faaNmsClient !== "undefined" ? faaNmsClient : null
        function onConnectionTestFinished(success, message) {
            if (root.faaNmsMode) {
                root.notamSourceConfigured = success
                root.notamSourceStatus = success
                    ? "Источник настроен · FAA NMS STAGING · соединение проверено"
                    : "Ошибка подключения · требуется проверка"
                root.wizardMessage = message
                root.wizardState = success ? "success" : "error"
            }
        }
    }

    Loader {
        anchors.fill: parent
        active: root.showTechnicalConsole
        sourceComponent: Component {
            Item {
                anchors.fill: parent
                IntegrationConsole { administratorStyle: true; anchors.fill: parent }
                Rectangle {
                    z: 5; anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 14
                    width: backLabel.implicitWidth + 26; height: 34; radius: 5
                    color: Theme.adminSelected; border.color: root.cyan
                    Text { font.family: "Roboto"; id: backLabel; anchors.centerIn: parent; text: "←  К интеграциям"; color: root.fg; font.pixelSize: 11 }
                    MouseArea { anchors.fill: parent; onClicked: { root.showTechnicalConsole = false; root.selectedKind = "" } }
                }
            }
        }
    }

    Flickable {
        anchors.fill: parent
        visible: !root.showTechnicalConsole
        clip: true
        contentWidth: width
        contentHeight: page.implicitHeight + 32
        Column {
            id: page
            x: 16; y: 16
            width: Math.max(0, parent.width - 32)
            spacing: 10
            Item {
                width: parent.width
                height: Math.max(44, heading.implicitHeight)
                Text { font.family: "Roboto";
                    id: heading
                    anchors.left: parent.left
                    anchors.right: addSourceButton.visible ? addSourceButton.left : parent.right
                    anchors.rightMargin: addSourceButton.visible ? 18 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.selectedKind === "weather" ? "Погода (WX)"
                         : root.selectedKind === "notam" ? "Подключение NOTAM / AIP" : "Внешние интеграции"
                    color: root.fg
                    font.pixelSize: 22
                    font.bold: false
                    wrapMode: Text.Wrap
                }
                Rectangle {
                    id: addSourceButton
                    visible: root.selectedKind === ""
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 174
                    height: 34
                    radius: 5
                    color: Theme.adminSelected
                    border.color: root.cyan
                    Text { font.family: "Roboto"; anchors.centerIn: parent; text: "+  Добавить источник"; color: root.fg; font.pixelSize: 12; font.bold: false }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.chooseSource("notam") }
                }
            }
            Text { font.family: "Roboto";
                width: parent.width; wrapMode: Text.Wrap
                text: root.selectedKind === "weather"
                      ? "Проверьте источники независимо. Эти запросы не меняют маршрут и не подтверждают готовность к полёту."
                      : root.selectedKind === "notam" ? "Настройка по шагам. Адрес принят — далее система запросит ключ и проверит чтение данных." : "Выберите направление. Кнопка «Добавить источник» открывает доступный мастер NOTAM; остальные адаптеры подключаются по мере реализации."
                color: root.muted; font.pixelSize: 13
            }

            Grid {
                id: weatherGrid
                visible: root.selectedKind === "weather"
                width: parent.width; spacing: 8
                columns: width >= 680 ? 2 : 1
                readonly property real tileWidth: (width - spacing * (columns - 1)) / columns
                Rectangle {
                    width: weatherGrid.tileWidth; height: windInfo.implicitHeight + 24
                    radius: Theme.adminRadius; color: root.card; border.color: root.line
                    Column {
                        id: windInfo
                        x: 12; y: 12; width: parent.width - 24; spacing: 8
                        Text { font.family: "Roboto"; width: parent.width; text: "NOAA GFS  ·  ВЕТЕР ПО МАРШРУТУ"; color: root.cyan; font.bold: false; font.pixelSize: 12; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
                        Rectangle { width: parent.width; height: 1; color: Theme.adminDivider }
                        Text { font.family: "Roboto";
                            width: parent.width; wrapMode: Text.Wrap; color: root.fg; font.pixelSize: 12
                            text: "NCEP NOMADS  /  GRIB2  /  сетка 0,25°\nВысоты над землёй 10, 20, 30, 40, 50, 80 и 100 м."
                        }
                        Text { font.family: "Roboto";
                            width: parent.width; wrapMode: Text.Wrap; color: root.muted; font.pixelSize: 12
                            text: "Проверка читает каталог NOAA без загрузки прогноза. Для расчёта ветра укажите время вылета UTC и буфер в профиле проверенного маршрута."
                        }
                        Rectangle {
                            width: parent.width; height: 34; radius: 4; color: Theme.adminSelected; border.color: root.cyan
                            opacity: root.windProbe ? 1 : 0.5
                            Text { font.family: "Roboto"; anchors.centerIn: parent; text: root.checkingWind ? "Отменить проверку" : "Проверить каталог NOAA"; color: root.cyan; font.bold: false; font.pixelSize: 12 }
                            MouseArea {
                                anchors.fill: parent; enabled: !!root.windProbe; cursorShape: Qt.PointingHandCursor
                                onClicked: root.checkingWind ? root.windProbe.cancel() : root.checkWindSource()
                            }
                        }
                        Text { font.family: "Roboto";
                            width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; font.pixelSize: 12
                            color: root.windListingFound ? root.green : root.amber
                            text: !root.windProbe ? "Сервис недоступен" : root.checkingWind ? "Проверка каталога…"
                                : root.windReport || "Каталог ещё не проверен"
                        }
                        Text { font.family: "Roboto";
                            width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 11; color: root.muted
                            text: typeof weatherCalculationServiceContext !== "undefined" && weatherCalculationServiceContext.decoderAvailable
                                ? "Декодер GRIB2 доступен" : "В этой сборке нет декодера GRIB2"
                        }
                    }
                }
                Rectangle {
                    width: weatherGrid.tileWidth; height: adminWeather.implicitHeight + 24
                    radius: Theme.adminRadius; color: root.card; border.color: root.line
                    PointWeatherCard {
                        id: adminWeather
                        x: 12; y: 12; width: parent.width - 24
                        administratorStyle: true
                        service: typeof adminPointWeather !== "undefined" ? adminPointWeather : null
                    }
                }
            }
            Rectangle {
                visible: root.selectedKind === "weather"
                width: 160; height: 34; radius: 5; color: Theme.adminSelected; border.color: root.cyan
                Text { font.family: "Roboto"; anchors.centerIn: parent; text: "←  К интеграциям"; color: root.fg; font.pixelSize: 12 }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.selectedKind = "" }
            }
            Rectangle {
                visible: root.selectedKind === "notam"
                width: parent.width; height: wizardCard.implicitHeight + 24
                radius: Theme.adminRadius; color: root.card; border.color: root.line
                Column {
                    id: wizardCard; anchors.fill: parent; anchors.margins: 12; spacing: 10
                    Row { spacing: 8
                        Repeater { model: ["Адрес","Ключ","Проверка"]
                            delegate: Row { required property string modelData; required property int index; spacing: 6
                                Rectangle { width: 22; height: 22; radius: 11; color: root.wizardStep >= index ? root.cyan : "#26394B"
                                    Text { font.family: "Roboto"; anchors.centerIn: parent; text: String(index + 1); color: root.wizardStep >= index ? "#07111B" : root.muted; font.pixelSize: 10; font.bold: false } }
                                Text { font.family: "Roboto"; anchors.verticalCenter: parent.verticalCenter; text: modelData; color: root.wizardStep === index ? root.fg : root.muted; font.pixelSize: 11 }
                            }
                        }
                    }
                    Text { font.family: "Roboto"; text: root.wizardStep === 0 ? "Шаг 1. Укажите адрес источника" : root.wizardStep === 1 ? "Шаг 2. Ключ доступа" : "Шаг 3. Проверка источника"; color: root.fg; font.pixelSize: 18; font.bold: false }
                    Text { font.family: "Roboto";
                        width: parent.width; wrapMode: Text.Wrap; color: root.muted; font.pixelSize: 12
                        text: root.wizardStep === 0 ? "Укажите базовый URL выбранного источника. Для FAA NMS используйте выданный адрес STAGING или FIT." : root.wizardStep === 1 ? (root.faaNmsMode ? (root.faaCredentialsSaved ? "Client ID и Client Secret уже сохранены в Windows Credential Manager. Оставьте оба поля пустыми, чтобы использовать сохранённые данные; введите оба значения только для замены." : "FAA NMS использует OAuth: введите Client ID и Client Secret. После сохранения они останутся в защищённом хранилище Windows и не потребуют повторного ввода.") : "Для NOTAC введите API-ключ/токен. Он сохраняется в системном защищённом хранилище.") : (root.faaNmsMode ? "Проверяется OAuth-аутентификация FAA NMS и доступность ping. Успешный ping ещё не означает, что NOTAM загружены." : "Тест проверяет ответ NOTAC REST API по ожидаемой JSON-схеме; он не подтверждает покрытие воздушного пространства РФ.")
                    }
                    TextField {
                        visible: root.wizardStep === 0
                        width: parent.width
                        text: root.endpointText
                        onTextChanged: root.endpointText = text
                        placeholderText: "https://provider.example/api"
                        color: root.fg; placeholderTextColor: root.muted
                        background: Rectangle { color: Theme.adminField; border.color: parent.activeFocus ? root.cyan : root.line; radius: 5 }
                    }
                    Text { font.family: "Roboto";
                        visible: root.wizardStep === 1 && root.faaNmsMode && root.faaCredentialsSaved
                        width: parent.width; wrapMode: Text.Wrap
                        text: "Сохранённые учётные данные найдены. Повторно вводить их не нужно."
                        color: root.green; font.pixelSize: 11
                    }
                    TextField {
                        visible: root.wizardStep === 1 && root.faaNmsMode
                        width: parent.width
                        text: root.faaClientIdText
                        onTextChanged: root.faaClientIdText = text
                        placeholderText: "FAA NMS Client ID"
                        color: root.fg; placeholderTextColor: root.muted
                        background: Rectangle { color: Theme.adminField; border.color: parent.activeFocus ? root.cyan : root.line; radius: 5 }
                    }
                    TextField {
                        visible: root.wizardStep === 1 && root.faaNmsMode
                        width: parent.width
                        text: root.faaClientSecretText
                        onTextChanged: root.faaClientSecretText = text
                        placeholderText: "FAA NMS Client Secret"
                        echoMode: TextInput.Password
                        color: root.fg; placeholderTextColor: root.muted
                        background: Rectangle { color: Theme.adminField; border.color: parent.activeFocus ? root.cyan : root.line; radius: 5 }
                    }
                    TextField {
                        visible: root.wizardStep === 1 && !root.faaNmsMode
                        width: parent.width
                        text: root.keyText
                        onTextChanged: root.keyText = text
                        placeholderText: "Ключ / токен (если требуется)"
                        echoMode: TextInput.Password
                        color: root.fg; placeholderTextColor: root.muted
                        background: Rectangle { color: Theme.adminField; border.color: parent.activeFocus ? root.cyan : root.line; radius: 5 }
                    }
                    Text { font.family: "Roboto";
                        visible: root.wizardStep === 2 || root.wizardMessage.length > 0
                        width: parent.width; wrapMode: Text.Wrap
                        text: root.wizardStep === 2 && root.faaNmsMode
                            ? "Результат теста FAA NMS: " + legacyConsole.faaNmsMessage
                            : root.wizardStep === 2 && root.selectedKind === "notam"
                                ? "Результат теста NOTAC: " + legacyConsole.notamApiStatus
                                    + (legacyConsole.notamApiError.length ? "\n" + legacyConsole.notamApiError : "")
                                    + (legacyConsole.notamApiSample.length ? "\nПример данных: " + legacyConsole.notamApiSample : "")
                                : root.wizardMessage
                        color: root.wizardState === "error" ? root.red
                            : root.wizardStep === 2 && legacyConsole.notamApiStatus === "CONNECTED / JSON VALID" ? root.green
                             : root.wizardStep === 2 && root.faaNmsMode && legacyConsole.faaNmsMessage.indexOf("succeeded") >= 0 ? root.green
                            : root.wizardStep === 2 ? root.amber : root.cyan
                        font.pixelSize: 11
                    }
                    Row { spacing: 10
                        Rectangle { visible: root.wizardStep > 0 && root.wizardStep < 2; width: 100; height: 38; radius: 5; color: Theme.adminField; border.color: root.line
                            Text { font.family: "Roboto"; anchors.centerIn: parent; text: "Назад"; color: root.fg; font.pixelSize: 12 }
                            MouseArea { anchors.fill: parent; onClicked: { root.wizardStep -= 1; root.wizardState = "idle"; root.wizardMessage = "" } }
                        }
                        Rectangle { visible: root.wizardStep === 0; width: 170; height: 38; radius: 5; color: Theme.adminSelected; border.color: root.cyan
                            Text { font.family: "Roboto"; anchors.centerIn: parent; text: "Принять адрес  →"; color: root.fg; font.pixelSize: 12; font.bold: false }
                            MouseArea { anchors.fill: parent; onClicked: root.validateEndpoint() }
                        }
                        Rectangle { visible: root.wizardStep === 1; width: 190; height: 38; radius: 5; color: Theme.adminSelected; border.color: root.cyan
                            Text { font.family: "Roboto"; anchors.centerIn: parent; text: "Сохранить и проверить  →"; color: root.fg; font.pixelSize: 12; font.bold: false }
                            MouseArea { anchors.fill: parent; onClicked: root.runNotamTest() }
                        }
                        Rectangle { visible: root.wizardStep === 2; width: 130; height: 38; radius: 5; color: Theme.adminField; border.color: root.line
                            Text { font.family: "Roboto"; anchors.centerIn: parent; text: "Повторить тест"; color: root.fg; font.pixelSize: 12 }
                            MouseArea { anchors.fill: parent; onClicked: root.runNotamTest() }
                        }
                        Rectangle { visible: root.wizardStep === 2; width: 100; height: 38; radius: 5; color: Theme.adminSelected; border.color: root.cyan
                            Text { font.family: "Roboto"; anchors.centerIn: parent; text: "Готово"; color: root.fg; font.pixelSize: 12; font.bold: false }
                            MouseArea { anchors.fill: parent; onClicked: { root.selectedKind = ""; root.wizardStep = 0; root.wizardMessage = ""; root.wizardState = "idle" } }
                        }
                    }
                }
            }

            Grid {
                id: integrationsGrid
                visible: root.selectedKind === ""
                width: parent.width
                columns: width < 620 ? 1 : width < 940 ? 2 : 3
                spacing: 8
                Repeater {
                    model: [
                        {title:"NOTAM / AIP",desc:"Аэронавигационные данные и ограничения.",status:root.notamSourceStatus,kind:"notam",state:root.notamSourceConfigured ? 1 : 2},
                        {title:"Погода (WX)",desc:"Ветер по маршруту и погода в выбранной точке.",status:"NOAA GFS  /  Open-Meteo",kind:"weather",state:1},
                        {title:"Карты и GIS",desc:"Картографические сервисы и спутниковые снимки.",status:"MapTiler · ключ настраивается отдельно",kind:"maps",state:1},
                        {title:"Рельеф и препятствия",desc:"Цифровая модель рельефа, высоты и препятствия.",status:"Рельеф: тестовый запрос · препятствия: не настроены",kind:"terrain",state:1},
                        {title:"БПЛА и автопилоты",desc:"MAVLink, телеметрия и управление.",status:"Адаптерный каталог в разработке",kind:"uav",state:0},
                        {title:"Связь и C2",desc:"Каналы связи, телеметрия и спутниковые системы.",status:"Не настроено",kind:"c2",state:0},
                        {title:"Страхование",desc:"Страховые сервисы и проверка покрытия.",status:"Провайдер не подключён",kind:"insurance",state:0},
                        {title:"Прочие интеграции",desc:"UTM, ATM, внешние API и другие сервисы.",status:"Требуется определить интерфейсы",kind:"other",state:0}
                    ]
                    delegate: Rectangle {
                        required property var modelData
                        width: (integrationsGrid.width - integrationsGrid.spacing * (integrationsGrid.columns - 1)) / integrationsGrid.columns
                        height: 122
                        radius: Theme.adminRadius
                        color: integrationHover.hovered && modelData.state !== 0 ? Theme.adminHover : root.card
                        border.color: integrationHover.hovered && modelData.state !== 0 ? root.cyan : root.line
                        HoverHandler { id: integrationHover }
                        Column {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 6
                            Text { font.family: "Roboto";
                                width: parent.width
                                height: 20
                                text: modelData.title
                                color: root.fg
                                font.pixelSize: 15
                                font.bold: false
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: 11
                                elide: Text.ElideRight
                            }
                            Rectangle { width: parent.width; height: 1; color: Theme.adminDivider }
                            Text { font.family: "Roboto";
                                width: parent.width
                                height: 30
                                text: modelData.desc
                                color: root.muted
                                font.pixelSize: 12
                                wrapMode: Text.Wrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }
                            Rectangle {
                                width: parent.width; height: 29; radius: 4
                                color: Theme.adminField
                                border.color: Theme.adminDivider
                                Text { font.family: "Roboto";
                                    anchors.fill: parent; anchors.margins: 4
                                    text: modelData.status
                                    color: modelData.kind === "notam" && root.notamSourceConfigured ? root.green : (modelData.state === 0 ? root.muted : root.amber)
                                    font.pixelSize: 11
                                    fontSizeMode: Text.Fit
                                    minimumPixelSize: 9
                                    wrapMode: Text.Wrap
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: modelData.state !== 0
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.chooseSource(modelData.kind)
                        }
                    }
                }
            }
            Rectangle {
                visible: root.selectedKind === ""
                width: parent.width; height: note.implicitHeight + 28; radius: 7; color: root.card; border.color: root.line
                Column { id: note; anchors.fill: parent; anchors.margins: 14; spacing: 7
                    Text { font.family: "Roboto"; text: "ВАЖНО"; color: root.cyan; font.pixelSize: 10; font.bold: false }
                    Text { font.family: "Roboto"; width: parent.width; wrapMode: Text.Wrap
                        text: "Статус соединения не равен готовности данных к планированию. Российский NOTAM-источник пока не подключён. NOAA GFS используется для расчёта ветра. Open-Meteo даёт справочный прогноз в точке. Авиационные METAR, SPECI и TAF ещё не подключены."
                        color: root.muted; font.pixelSize: 11
                    }
                }
            }
        }
    }
}