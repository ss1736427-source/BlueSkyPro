import QtQuick
import QtQuick.Controls

Item {
    id: root
    property bool administratorStyle: false
    property int selectedIntegration: 0
    property string latitudeText: ""
    property string longitudeText: ""
    property string demStatus: "NOT TESTED"
    property string notamStatus: "ACCESS NOT CONFIGURED"
    property string notamBaseUrl: "https://notac.aero/api/v1"
    property string notamApiKey: ""
    property string notamApiStatus: "NOT CONFIGURED"
    property string notamApiError: ""
    property int notamApiCount: -1
    property string notamApiSample: ""
    property string natsXmlStatus: "NOT TESTED"
    property string natsXmlError: ""
    property int natsXmlNotamCount: -1
    property string natsXmlSample: ""
    property string icaoApiKey: ""
    property string mapTilerApiKey: ""
    property string mapTilerDemApiKey: ""
    property string wxCommercialApiKey: ""
    property bool notamSecretSaved: false
    property bool icaoSecretSaved: false
    property bool mapTilerSecretSaved: false
    property bool mapTilerDemSecretSaved: false
    property bool wxSecretSaved: false
    property string credentialStoreStatus: "CHECKING"
    property string credentialStoreMessage: ""
    property string faaClientIdInput: ""
    property string faaClientSecretInput: ""
    property string faaNmsMessage: "Credentials not configured; no live FAA connection has been verified."
    property int faaNotamRecordCount: -1
    property int faaNotamGeometryCount: -1
    property string faaNotamSnapshot: ""
    property string faaNotamQueryMessage: "NOTAM query not run. Connection test does not download records."
    property real faaNotamRadiusNm: 25
    property var demResult: null
    property string demError: ""
    readonly property color panel: root.administratorStyle ? Theme.adminCard : "#0B1724"
    readonly property color line: root.administratorStyle ? Theme.adminLine : "#26394B"
    readonly property color text: root.administratorStyle ? Theme.adminText : "#E8EEF5"
    readonly property color muted: root.administratorStyle ? Theme.adminMuted : "#8EA2B8"
    readonly property color cyan: root.administratorStyle ? Theme.adminAccent : "#00B9F0"
    readonly property color amber: root.administratorStyle ? Theme.adminAmber : "#FFD166"
    readonly property color green: root.administratorStyle ? Theme.adminGreen : "#38C172"
    readonly property color red: "#E74C3C"


    function credentialVaultAvailable() { return typeof credentialVault !== "undefined" && credentialVault !== null }
    function refreshCredentialStates() {
        if (!credentialVaultAvailable()) {
            notamSecretSaved = false; icaoSecretSaved = false; mapTilerSecretSaved = false; mapTilerDemSecretSaved = false; wxSecretSaved = false
            credentialStoreStatus = "NATIVE VAULT UNAVAILABLE"; return
        }
        notamSecretSaved = credentialVault.hasSecret("notam")
        icaoSecretSaved = credentialVault.hasSecret("icao")
        mapTilerSecretSaved = credentialVault.hasSecret("maptiler")
        mapTilerDemSecretSaved = credentialVault.hasSecret("maptiler_dem")
        wxSecretSaved = credentialVault.hasSecret("weather")
        credentialStoreStatus = credentialVault.backendStatus()
    }
    function providerSecret(provider, enteredValue) {
        var candidate = String(enteredValue || "").trim()
        if (candidate.length > 0) return candidate
        if (credentialVaultAvailable() && credentialVault.hasSecret(provider)) return credentialVault.readSecret(provider)
        return ""
    }
    function saveProviderSecret(provider) {
        if (!credentialVaultAvailable()) { credentialStoreMessage = "Native credential vault unavailable. No key saved."; return }
        var candidate = ""
        if (provider === "notam") candidate = notamApiKey
        else if (provider === "icao") candidate = icaoApiKey
        else if (provider === "maptiler") candidate = mapTilerApiKey
        else if (provider === "maptiler_dem") candidate = mapTilerDemApiKey.trim()
        else if (provider === "weather") candidate = wxCommercialApiKey
        if (String(candidate || "").trim().length === 0) { credentialStoreMessage = "Enter a key before saving."; return }
        if (!credentialVault.saveSecret(provider, candidate)) { credentialStoreMessage = "SAVE FAILED: " + credentialVault.lastError; return }
        if (provider === "notam") notamApiKey = ""
        else if (provider === "icao") icaoApiKey = ""
        else if (provider === "maptiler") mapTilerApiKey = ""
        else if (provider === "maptiler_dem") mapTilerDemApiKey = ""
        else if (provider === "weather") wxCommercialApiKey = ""
        credentialStoreMessage = provider.toUpperCase() + " key saved to " + credentialVault.backendStatus() + "."
            + (provider === "maptiler_dem" ? " Restart BlueSky PRO; access is not yet verified." : "")
        refreshCredentialStates()
    }
    function deleteProviderSecret(provider) {
        if (!credentialVaultAvailable()) { credentialStoreMessage = "Native credential vault unavailable. No key deleted."; return }
        if (!credentialVault.deleteSecret(provider)) { credentialStoreMessage = "DELETE FAILED: " + credentialVault.lastError; return }
        credentialStoreMessage = provider.toUpperCase() + " saved key deleted."
            + (provider === "maptiler_dem" ? " Restart BlueSky PRO to apply." : "")
        refreshCredentialStates()
    }

    function saveFaaNmsCredentials() {
        if (!credentialVaultAvailable()) { faaNmsMessage = "Native credential vault unavailable; credentials were not saved."; return }
        var clientId = String(faaClientIdInput || "").trim()
        var clientSecret = String(faaClientSecretInput || "")
        if (clientId.length === 0 || clientSecret.length === 0) { faaNmsMessage = "Enter both Client ID and Client Secret."; return }
        if (!credentialVault.saveSecret("faa_nms_client_id", clientId)) { faaNmsMessage = "Client ID save failed: " + credentialVault.lastError; return }
        if (!credentialVault.saveSecret("faa_nms_client_secret", clientSecret)) { faaNmsMessage = "Client Secret save failed: " + credentialVault.lastError; return }
        faaClientIdInput = ""; faaClientSecretInput = ""
        faaNmsMessage = "FAA NMS OAuth credentials saved separately in Windows Credential Manager."
    }
    function deleteFaaNmsCredentials() {
        if (!credentialVaultAvailable()) { faaNmsMessage = "Native credential vault unavailable."; return }
        var idDeleted = credentialVault.deleteSecret("faa_nms_client_id")
        var secretDeleted = credentialVault.deleteSecret("faa_nms_client_secret")
        faaNmsMessage = idDeleted && secretDeleted ? "FAA NMS OAuth credentials deleted." : "Credential deletion failed: " + credentialVault.lastError
    }

    Connections {
        target: typeof faaNmsClient !== "undefined" ? faaNmsClient : null
        function onConnectionTestFinished(success, message) { root.faaNmsMessage = message }
        function onNotamQueryFinished(success, message) {
            // Failed refreshes do not replace the last accepted immutable snapshot.
            // Keep its count and ID visible so the UI cannot imply that prior data vanished.
            root.faaNotamQueryMessage = success
                    ? message
                    : (message + (root.faaNotamRecordCount >= 0 && root.faaNotamSnapshot.length > 0
                                  ? " Previous accepted snapshot remains displayed: "
                                    + root.faaNotamSnapshot + " (" + root.faaNotamRecordCount + " records)."
                                  : " No accepted snapshot is available."));
        }
        function onNotamRecordsChanged() {
            if (typeof faaNmsClient === "undefined") return
            var records = faaNmsClient.notamRecords || []
            root.faaNotamRecordCount = records.length
            root.faaNotamGeometryCount = 0
            for (var i = 0; i < records.length; ++i) {
                var geometry = records[i].geometryJson || ""
                try { var parsed = JSON.parse(geometry); if (parsed && parsed.type) root.faaNotamGeometryCount++ } catch (error) {}
            }
            root.faaNotamSnapshot = String(faaNmsClient.notamSnapshotId || "")
        }
    }

    function coordinatesValid() {
        var lat = Number(latitudeText)
        var lon = Number(longitudeText)
        return latitudeText.trim() !== "" && longitudeText.trim() !== ""
                && isFinite(lat) && isFinite(lon)
                && lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180
    }

    function requestElevation() {
        if (!coordinatesValid()) {
            demStatus = "INVALID COORDINATES"
            demError = "Enter latitude (-90…90) and longitude (-180…180)."
            demResult = null
            return
        }
        demStatus = "CONNECTING"
        demError = ""
        demResult = null
        var url = "https://api.open-meteo.com/v1/elevation?latitude="
                + Number(latitudeText) + "&longitude=" + Number(longitudeText)
        var request = new XMLHttpRequest()
        request.onreadystatechange = function() {
            if (request.readyState !== XMLHttpRequest.DONE)
                return
            if (request.status >= 200 && request.status < 300) {
                try {
                    var parsed = JSON.parse(request.responseText)
                    if (!parsed.elevation || parsed.elevation.length < 1
                            || !isFinite(Number(parsed.elevation[0])))
                        throw new Error("Response has no valid elevation value")
                    root.demResult = parsed
                    root.demStatus = "CONNECTED / DATA RECEIVED"
                    root.demError = ""
                } catch (error) {
                    root.demStatus = "INVALID RESPONSE"
                    root.demError = String(error)
                }
            } else {
                root.demStatus = "CONNECTION FAILED"
                root.demError = "HTTP " + request.status + ": " + request.statusText
            }
        }
        request.open("GET", url)
        request.send()
    }

    function requestNotamApiTest() {
        var base = notamBaseUrl.trim()
        while (base.endsWith("/"))
            base = base.slice(0, -1)
        if (base.length === 0) {
            notamApiStatus = "CONFIGURATION ERROR"
            notamApiError = "Enter the provider API base URL."
            return
        }
        var apiKey = providerSecret("notam", notamApiKey)
        if (apiKey.length === 0) {
            notamApiStatus = "KEY REQUIRED"
            notamApiError = "Enter a token or save one to the system credential vault."
            return
        }
        notamApiStatus = "CONNECTING"
        notamApiError = ""
        notamApiCount = -1
        notamApiSample = ""
        var request = new XMLHttpRequest()
        request.timeout = 15000
        request.onreadystatechange = function() {
            if (request.readyState !== XMLHttpRequest.DONE)
                return
            if (request.status >= 200 && request.status < 300) {
                try {
                    var parsed = JSON.parse(request.responseText)
                    if (!parsed || !Array.isArray(parsed.results) || parsed.count === undefined)
                        throw new Error("Response does not match the expected NOTAC NOTAM search envelope.")
                    root.notamApiCount = Number(parsed.count)
                    if (parsed.results.length > 0) {
                        var first = parsed.results[0]
                        root.notamApiSample = String(first.number || first.id || "NOTICE")
                                + " | " + String(first.status || "STATUS UNKNOWN")
                                + " | " + String(first.text || "No source text returned").slice(0, 240)
                    } else {
                        root.notamApiSample = "Valid API response; no matching notices returned for the test query."
                    }
                    root.notamApiStatus = "CONNECTED / JSON VALID"
                    root.notamApiError = ""
                } catch (error) {
                    root.notamApiStatus = "INVALID RESPONSE"
                    root.notamApiError = String(error)
                }
            } else {
                root.notamApiStatus = request.status === 401 ? "AUTHENTICATION FAILED"
                    : request.status === 402 ? "API QUOTA EXHAUSTED"
                    : request.status === 403 ? "ACCESS DENIED"
                    : request.status === 429 ? "RATE LIMITED"
                    : "CONNECTION FAILED"
                root.notamApiError = "HTTP " + request.status + ": " + request.statusText
            }
        }
        request.ontimeout = function() {
            root.notamApiStatus = "TIMEOUT"
            root.notamApiError = "No response within 15 seconds."
        }
        request.onerror = function() {
            root.notamApiStatus = "NETWORK ERROR"
            root.notamApiError = "Request failed. Check network access, TLS and provider availability."
        }
        request.open("GET", base + "/notam/?country_code=US&status=active&page=1")
        request.setRequestHeader("Authorization", "Bearer " + apiKey)
        request.setRequestHeader("Accept", "application/json")
        request.send()
    }

    // Public NATS contingency PIB is used only as a free UK NOTAM/XML integration test source.
    // Its XML schema is not declared by NATS and may change; this does not cover Russian airspace.
    function requestNatsPibTest() {
        natsXmlStatus = "CONNECTING"
        natsXmlError = ""
        natsXmlNotamCount = -1
        natsXmlSample = ""
        var request = new XMLHttpRequest()
        request.timeout = 20000
        request.onreadystatechange = function() {
            if (request.readyState !== XMLHttpRequest.DONE)
                return
            if (request.status >= 200 && request.status < 300) {
                var body = String(request.responseText || "").trim()
                if (body.length === 0 || body.charAt(0) !== "<" || body.indexOf(">") < 0) {
                    root.natsXmlStatus = "INVALID XML RESPONSE"
                    root.natsXmlError = "Response is empty or does not look like XML."
                    return
                }
                // Connectivity/schema smoke test only. Do not treat this heuristic count as a
                // validated NOTAM count until a versioned XML parser is implemented.
                var matches = body.match(/<(?:[A-Za-z0-9_]+:)?NOTAM(?:\s|>)/gi)
                root.natsXmlNotamCount = matches ? matches.length : 0
                root.natsXmlSample = body.slice(0, 260).replace(/\s+/g, " ")
                root.natsXmlStatus = "CONNECTED / XML RECEIVED — PARSER NOT VALIDATED"
            } else {
                root.natsXmlStatus = "HTTP " + request.status + " FAILED"
                root.natsXmlError = request.statusText || "HTTP request failed."
            }
        }
        request.ontimeout = function() {
            root.natsXmlStatus = "TIMEOUT"
            root.natsXmlError = "No response within 20 seconds."
        }
        request.onerror = function() {
            root.natsXmlStatus = "NETWORK ERROR"
            root.natsXmlError = "Request failed. Check network/TLS access and whether the source permits this client request."
        }
        request.open("GET", "https://pibs.nats.co.uk/operational/pibs/PIB.xml")
        request.setRequestHeader("Accept", "application/xml, text/xml")
        request.send()
    }

    function statusColor(status) {
        if (status.indexOf("CONNECTED") === 0)
            return green
        if (status.indexOf("FAILED") >= 0 || status.indexOf("INVALID") >= 0)
            return red
        if (status.indexOf("NOT TESTED") >= 0 || status.indexOf("ACCESS") >= 0)
            return amber
        return cyan
    }

    Component.onCompleted: root.refreshCredentialStates()

    Rectangle { anchors.fill: parent; color: "transparent" }

    Flickable {
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight + 48
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column
            x: 24
            y: 24
            width: parent.width - 48
            spacing: 14

            Column {
                width: parent.width
                spacing: 5
                Text { text: "EXTERNAL INTEGRATIONS"; color: root.text; font.family: "Roboto"; font.pixelSize: 22; font.bold: false }
                Text { text: "ADMINISTRATOR / LIVE SOURCE CONNECTIONS"; color: root.muted; font.family: "Roboto"; font.pixelSize: 10 }
            }

            Rectangle {
                width: parent.width
                height: 112
                radius: root.administratorStyle ? Theme.adminRadius : 4
                color: root.panel
                border.color: root.line
                Column {
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8
                    Text { text: "TEST LOCATION / WGS84"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 10; font.bold: false }
                    Row {
                        width: parent.width
                        spacing: 12
                        Column {
                            width: (parent.width - 12) / 2
                            spacing: 4
                            Text { text: "LATITUDE"; color: root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            TextField {
                                width: parent.width
                                height: 34
                                text: root.latitudeText
                                placeholderText: "e.g. 55.7558"
                                color: root.text
                                onTextChanged: root.latitudeText = text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                        }
                        Column {
                            width: (parent.width - 12) / 2
                            spacing: 4
                            Text { text: "LONGITUDE"; color: root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            TextField {
                                width: parent.width
                                height: 34
                                text: root.longitudeText
                                placeholderText: "e.g. 37.6173"
                                color: root.text
                                onTextChanged: root.longitudeText = text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                        }
                    }
                    Text { text: "For this initial test, enter a location manually. Route-based sampling is not connected yet."; color: root.muted; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                }
            }

            Grid {
                width: parent.width
                columns: 2
                spacing: 12

                Rectangle {
                    width: (column.width - 12) / 2
                    height: wxCard.implicitHeight + 24
                    radius: root.administratorStyle ? Theme.adminRadius : 4
                    color: root.panel
                    border.color: root.line
                    PointWeatherCard {
                        id: wxCard
                        administratorStyle: root.administratorStyle
                        x: 12; y: 12
                        width: parent.width - 24
                        service: typeof adminPointWeather !== "undefined" ? adminPointWeather : null
                        externalInputs: true
                        latitudeText: root.latitudeText
                        longitudeText: root.longitudeText
                        onLatitudeTextChanged: if (visible) resetPoint()
                        onLongitudeTextChanged: if (visible) resetPoint()
                    }
                }

                Rectangle {
                    width: (column.width - 12) / 2
                    height: demCard.implicitHeight + 24
                    radius: root.administratorStyle ? Theme.adminRadius : 4
                    color: root.panel
                    border.color: root.line
                    Column {
                        id: demCard
                        x: 12; y: 12
                        width: parent.width - 24
                        spacing: 8
                        Text { text: "TERRAIN / OPEN-METEO ELEVATION"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false; wrapMode: Text.Wrap }
                        Text { text: root.demStatus; color: root.statusColor(root.demStatus); font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                        Text {
                            width: parent.width
                            text: root.demResult
                                  ? "COORDINATE " + root.latitudeText + ", " + root.longitudeText
                                    + "\\nELEVATION " + root.demResult.elevation[0] + " m"
                                  : "Point elevation will appear here after a successful request."
                            color: root.text; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap
                        }
                        Text { visible: root.demError !== ""; width: parent.width; text: root.demError; color: root.red; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                        Rectangle {
                            width: parent.width; height: 34; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                            Text { anchors.centerIn: parent; text: "FETCH POINT ELEVATION"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                            MouseArea { anchors.fill: parent; onClicked: root.requestElevation() }
                        }
                        Text { width: parent.width; text: "This is a point query, not a terrain profile or obstacle database. Source resolution and vertical datum must be verified before operational use."; color: root.muted; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: notamColumn.implicitHeight + 24
                radius: root.administratorStyle ? Theme.adminRadius : 4
                color: root.panel
                border.color: root.line
                Column {
                    id: notamColumn
                    x: 12; y: 12
                    width: parent.width - 24
                    spacing: 8
                    Text { text: "NOTAM / AIP — RUSSIAN FEDERATION"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                    Text { text: root.notamStatus; color: root.amber; font.family: "Roboto"; font.pixelSize: 9 }
                    Text {
                        width: parent.width
                        text: "Official source: Centre for Aeronautical Information (CAI), State ATM Corporation. The official NOTAM service is identified, but a public machine-readable API, automated access terms and credentials have not been verified. No NOTAM feed is being parsed or treated as connected."
                        color: root.text; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap
                    }
                    Rectangle {
                        width: 240; height: 34; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                        Text { anchors.centerIn: parent; text: "OPEN OFFICIAL NOTAM PORTAL"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                        MouseArea { anchors.fill: parent; onClicked: Qt.openUrlExternally("https://aip.caica.ru/notam/") }
                    }
                    Text { width: parent.width; text: "Next integration step: confirm the official machine-readable delivery channel and access rights. Until then, NOTAM status remains UNAVAILABLE and must block operational release."; color: root.amber; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                }
            }

            Rectangle {
                width: parent.width
                height: providerNodes.implicitHeight + 28
                radius: root.administratorStyle ? Theme.adminRadius : 4
                color: root.panel
                border.color: root.line
                Column {
                    id: providerNodes
                    x: 14; y: 14
                    width: parent.width - 28
                    spacing: 12
                    Text { text: "PROVIDER CONNECTION NODES"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 12; font.bold: false }
                    Text {
                        width: parent.width
                        text: "Setup: obtain the provider key, paste it into the masked field, select SAVE KEY, then test the connection. Keys are stored in the current Windows user Credential Manager, not in QSettings or the repository. Unsupported platforms fail closed."
                        color: root.text; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap
                    }

                    Rectangle {
                        width: parent.width
                        height: faaNmsNode.implicitHeight + 24
                        color: root.administratorStyle ? Theme.adminField : "#101F2D"; border.color: root.line; radius: root.administratorStyle ? Theme.adminRadius : 4
                        Column {
                            id: faaNmsNode
                            x: 12; y: 12; width: parent.width - 24; spacing: 7
                            Text { text: "FAA NMS / US TEST SOURCE"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                            Text { text: "Environment: " + (typeof faaNmsClient !== "undefined" ? faaNmsClient.environment : "CLIENT UNAVAILABLE") + " · Status: " + (typeof faaNmsClient !== "undefined" ? faaNmsClient.status : "UNAVAILABLE"); color: root.muted; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { text: "Enter the FAA-provisioned staging credentials. They are saved as separate Windows Credential Manager entries; never paste credentials into source code or chat."; width: parent.width; color: root.amber; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            TextField {
                                width: parent.width; height: 32; text: root.faaClientIdInput
                                onTextChanged: root.faaClientIdInput = text
                                placeholderText: "FAA NMS Client ID"; color: root.text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            TextField {
                                width: parent.width; height: 32; text: root.faaClientSecretInput
                                onTextChanged: root.faaClientSecretInput = text
                                echoMode: TextInput.Password; passwordCharacter: "•"
                                placeholderText: "FAA NMS Client Secret"; color: root.text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            Row { width: parent.width; spacing: 8
                                Rectangle { width: (parent.width - 16) / 3; height: 32; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "SAVE"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.saveFaaNmsCredentials() } }
                                Rectangle { width: (parent.width - 16) / 3; height: 32; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "TEST CONNECTION"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 8; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: if (typeof faaNmsClient !== "undefined") faaNmsClient.testConnection() } }
                                Rectangle { width: (parent.width - 16) / 3; height: 32; radius: 3; color: "#241D20"; border.color: root.red
                                    Text { anchors.centerIn: parent; text: "DELETE"; color: root.red; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.deleteFaaNmsCredentials() } }
                            }
                            Text { text: root.faaNmsMessage; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Row { width: parent.width; spacing: 8
                                Text { text: "SEARCH RADIUS (NM)"; color: root.muted; font.family: "Roboto"; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
                                TextField { width: 90; height: 30; text: String(root.faaNotamRadiusNm); validator: DoubleValidator { bottom: 0.1; top: 100; decimals: 1 }
                                    onEditingFinished: { var n = Number(text); if (isFinite(n) && n > 0 && n <= 100) root.faaNotamRadiusNm = n; else text = String(root.faaNotamRadiusNm) }
                                    color: root.text; background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                                }
                                Rectangle { width: 180; height: 32; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "QUERY NOTAM RECORDS"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: {
                                        if (typeof faaNmsClient === "undefined") { root.faaNotamQueryMessage = "FAA NMS client unavailable."; return }
                                        if (!root.coordinatesValid()) { root.faaNotamQueryMessage = "Enter valid WGS84 latitude and longitude in TEST LOCATION above."; return }
                                        root.faaNotamQueryMessage = "NOTAM QUERY IN PROGRESS…"
                                        faaNmsClient.queryNotams(Number(root.latitudeText), Number(root.longitudeText), root.faaNotamRadiusNm)
                                    } }
                                }
                            }
                            Text { text: "QUERY RESULT: " + root.faaNotamQueryMessage; width: parent.width; color: root.faaNotamRecordCount >= 0 ? root.green : root.amber; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { visible: root.faaNotamRecordCount >= 0; text: "NORMALIZED RECORDS: " + root.faaNotamRecordCount + " · RECORDS WITH GEOMETRY JSON: " + root.faaNotamGeometryCount + "\nSNAPSHOT: " + root.faaNotamSnapshot + "\nMAP INPUT: records are bound to MapTilerWebMap; visible zone rendering still requires valid GeoJSON and a loaded map style."; width: parent.width; color: root.text; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { text: "Test scope: TEST CONNECTION checks OAuth + ping only. QUERY NOTAM RECORDS is a separate data request. This does not feed the flight-safety validator. FAA NMS is a US test source, not an authoritative Russian NOTAM feed."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: notacNode.implicitHeight + 24
                        color: root.administratorStyle ? Theme.adminField : "#101F2D"; border.color: root.line; radius: root.administratorStyle ? Theme.adminRadius : 4
                        Column {
                            id: notacNode
                            x: 12; y: 12; width: parent.width - 24; spacing: 7
                            Text { text: "NOTAM NODE / NOTAC REST JSON"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                            Text { text: "TEST PROVIDER · NOTAM dataset is FAA-sourced; this tests transport/auth/schema only, not Russian airspace coverage."; width: parent.width; color: root.amber; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            Text { text: "API BASE URL"; color: root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            TextField {
                                width: parent.width; height: 34
                                text: root.notamBaseUrl
                                onTextChanged: root.notamBaseUrl = text
                                color: root.text; selectByMouse: true
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            Text { text: "API TOKEN · paste the secret key here"; color: root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            TextField {
                                width: parent.width; height: 34
                                text: root.notamApiKey
                                onTextChanged: root.notamApiKey = text
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                placeholderText: "NOTAC token; save before restart"
                                color: root.text; selectByMouse: true
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            Text { text: root.notamSecretSaved ? "KEY SAVED IN SYSTEM VAULT" : "NO SAVED KEY"; color: root.notamSecretSaved ? root.green : root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            Row { width: parent.width; spacing: 6
                                Rectangle { width: (parent.width - 12) / 3; height: 32; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "SAVE KEY"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.saveProviderSecret("notam") } }
                                Rectangle { width: (parent.width - 12) / 3; height: 32; radius: 3; color: "#241D20"; border.color: root.red
                                    Text { anchors.centerIn: parent; text: "DELETE KEY"; color: root.red; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.deleteProviderSecret("notam") } }
                                Rectangle { width: (parent.width - 12) / 3; height: 32; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "TEST API"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.requestNotamApiTest() } }
                            }
                            Text { text: root.notamApiStatus; color: root.statusColor(root.notamApiStatus); font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { visible: root.notamApiError !== ""; text: root.notamApiError; width: parent.width; color: root.red; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { visible: root.notamApiCount >= 0; text: "MATCHING RECORDS: " + root.notamApiCount + "\\nSAMPLE: " + root.notamApiSample; width: parent.width; color: root.text; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { text: "API docs: https://notac.aero/api/ · token is sent in the Authorization: Bearer header, never in the URL."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: natsNode.implicitHeight + 24
                        color: root.administratorStyle ? Theme.adminField : "#101F2D"; border.color: root.line; radius: root.administratorStyle ? Theme.adminRadius : 4
                        Column {
                            id: natsNode
                            x: 12; y: 12; width: parent.width - 24; spacing: 7
                            Text { text: "FREE TEST SOURCE / NATS UK PUBLIC PIB XML"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                            Text { text: "No API key configured. Public UK NOTAM PIB is updated hourly and covers UK notices; it is a connectivity/XML smoke test only, not a Russian source or operational briefing."; width: parent.width; color: root.amber; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            Text { text: root.natsXmlStatus; width: parent.width; color: root.statusColor(root.natsXmlStatus); font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { visible: root.natsXmlError !== ""; text: root.natsXmlError; width: parent.width; color: root.red; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Text { visible: root.natsXmlNotamCount >= 0; text: "HEURISTIC <NOTAM> TAG COUNT: " + root.natsXmlNotamCount + "\\nXML PREVIEW: " + root.natsXmlSample; width: parent.width; color: root.text; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                            Rectangle { width: parent.width; height: 34; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                Text { anchors.centerIn: parent; text: "FETCH PUBLIC UK NOTAM XML"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                MouseArea { anchors.fill: parent; onClicked: root.requestNatsPibTest() }
                            }
                            Text { text: "Source: https://pibs.nats.co.uk/operational/pibs/PIB.xml · NATS states the XML schema is undeclared and may change. Tag count is diagnostic only; no normalized NOTAM records are passed to the safety core."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 9; wrapMode: Text.Wrap }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: icaoNode.implicitHeight + 24
                        color: root.administratorStyle ? Theme.adminField : "#101F2D"; border.color: root.line; radius: root.administratorStyle ? Theme.adminRadius : 4
                        Column {
                            id: icaoNode
                            x: 12; y: 12; width: parent.width - 24; spacing: 6
                            Text { text: "ICAO NOTAM API / FUTURE ALTERNATE"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                            Text { text: "Key field is provided for configuration planning. Endpoint parameters and Russian/UAS coverage must be verified before enabling a live test."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            TextField {
                                width: parent.width; height: 32
                                text: root.icaoApiKey
                                onTextChanged: root.icaoApiKey = text
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                placeholderText: "ICAO API key"
                                color: root.text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            Text { text: root.icaoSecretSaved ? "KEY SAVED IN SYSTEM VAULT" : "NO SAVED KEY"; color: root.icaoSecretSaved ? root.green : root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            Row { width: parent.width; spacing: 8
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "SAVE KEY"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.saveProviderSecret("icao") } }
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: "#241D20"; border.color: root.red
                                    Text { anchors.centerIn: parent; text: "DELETE KEY"; color: root.red; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.deleteProviderSecret("icao") } }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: mapNode.implicitHeight + 24
                        color: root.administratorStyle ? Theme.adminField : "#101F2D"; border.color: root.line; radius: root.administratorStyle ? Theme.adminRadius : 4
                        Column {
                            id: mapNode
                            x: 12; y: 12; width: parent.width - 24; spacing: 7
                            Text { text: "MAP NODE / MAPTILER"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                            Text { text: "Ключ веб-карты MapTiler (User-Agent BlueSkyPRO-MAP/1.0). Для одного ключа карты и DEM: Allowed User-Agent = BlueSkyPRO-; HTTP-источники для настольного приложения не задавать. Применяется после перезапуска, если не задан ключ в переменной окружения."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            TextField {
                                width: parent.width; height: 34
                                text: root.mapTilerApiKey
                                onTextChanged: root.mapTilerApiKey = text
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                placeholderText: "MapTiler API key"
                                color: root.text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            Text { text: root.mapTilerSecretSaved ? "KEY SAVED IN SYSTEM VAULT" : "NO SAVED KEY"; color: root.mapTilerSecretSaved ? root.green : root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            Row { width: parent.width; spacing: 8
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "SAVE KEY"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.saveProviderSecret("maptiler") } }
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: "#241D20"; border.color: root.red
                                    Text { anchors.centerIn: parent; text: "DELETE KEY"; color: root.red; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.deleteProviderSecret("maptiler") } }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: demNode.implicitHeight + 24
                        color: root.administratorStyle ? Theme.adminField : "#101F2D"; border.color: root.line; radius: root.administratorStyle ? Theme.adminRadius : 4
                        Column {
                            id: demNode
                            x: 12; y: 12; width: parent.width - 24; spacing: 7
                            Text { text: "DEM 30 m / MAPTILER"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                            Text { text: "Ключ для нативных запросов рельефа (User-Agent BlueSkyPRO-DEM/1.0). Можно использовать тот же ключ, что и для карты, с общим разрешением BlueSkyPRO-; отдельный DEM-ключ также поддерживается. Сохраните и перезапустите."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            TextField {
                                width: parent.width; height: 34
                                text: root.mapTilerDemApiKey
                                onTextChanged: root.mapTilerDemApiKey = text
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                placeholderText: "MapTiler DEM API key"
                                color: root.text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            Text { text: root.mapTilerDemSecretSaved ? "КЛЮЧ СОХРАНЁН · ДОСТУП НЕ ПРОВЕРЕН" : "ОТДЕЛЬНЫЙ КЛЮЧ НЕ СОХРАНЁН"; color: root.amber; font.family: "Roboto"; font.pixelSize: 9 }
                            Text { text: "Приоритет: BLUESKY_MAPTILER_DEM_API_KEY → сохранённый DEM-ключ → общий ключ (если отдельный не задан)."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            Row { width: parent.width; spacing: 8
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "SAVE KEY"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.saveProviderSecret("maptiler_dem") } }
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: "#241D20"; border.color: root.red
                                    Text { anchors.centerIn: parent; text: "DELETE KEY"; color: root.red; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.deleteProviderSecret("maptiler_dem") } }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width
                        height: wxNode.implicitHeight + 24
                        color: root.administratorStyle ? Theme.adminField : "#101F2D"; border.color: root.line; radius: root.administratorStyle ? Theme.adminRadius : 4
                        Column {
                            id: wxNode
                            x: 12; y: 12; width: parent.width - 24; spacing: 7
                            Text { text: "WEATHER NODE / OPEN-METEO"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 11; font.bold: false }
                            Text { text: "The current prototype uses public Open-Meteo endpoints without an API key. Do not paste a paid-provider key here expecting it to affect the current request; commercial-provider adapter selection is not implemented."; width: parent.width; color: root.muted; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap }
                            TextField {
                                width: parent.width; height: 34
                                text: root.wxCommercialApiKey
                                onTextChanged: root.wxCommercialApiKey = text
                                echoMode: TextInput.Password
                                passwordCharacter: "•"
                                placeholderText: "Future commercial WX key"
                                color: root.text
                                background: Rectangle { color: root.administratorStyle ? Theme.adminField : "#07111B"; border.color: parent.activeFocus ? root.cyan : root.line; radius: 4 }
                            }
                            Text { text: root.wxSecretSaved ? "KEY SAVED IN SYSTEM VAULT" : "NO SAVED KEY"; color: root.wxSecretSaved ? root.green : root.muted; font.family: "Roboto"; font.pixelSize: 9 }
                            Row { width: parent.width; spacing: 8
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: root.administratorStyle ? Theme.adminSelected : "#10283A"; border.color: root.cyan
                                    Text { anchors.centerIn: parent; text: "SAVE KEY"; color: root.cyan; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.saveProviderSecret("weather") } }
                                Rectangle { width: (parent.width - 8) / 2; height: 30; radius: 3; color: "#241D20"; border.color: root.red
                                    Text { anchors.centerIn: parent; text: "DELETE KEY"; color: root.red; font.family: "Roboto"; font.pixelSize: 9; font.bold: false }
                                    MouseArea { anchors.fill: parent; onClicked: root.deleteProviderSecret("weather") } }
                            }
                        }
                    }

                    Text {
                        width: parent.width
                        text: "SECURITY: secrets are stored in Windows Credential Manager. They are not written to QSettings or the repository. ICAO and commercial-weather keys are stored for future adapter work but are not used by a live adapter yet. MapTiler map and native DEM credentials are loaded at startup from their separate vault entries when the corresponding environment-variable keys are absent."
                        color: root.amber; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap
                    }
                }
            }

            Text {
                width: parent.width
                text: "CREDENTIAL VAULT: " + root.credentialStoreStatus + (root.credentialStoreMessage === "" ? "" : "\n" + root.credentialStoreMessage) + "\nDATA SAFETY: a successful HTTP response proves transport only. Source timestamp, coverage, integrity, freshness, licence, vertical datum and schema must be validated separately. These initial requests do not authorise flight release."
                color: root.muted; font.family: "Roboto"; font.pixelSize: 10; wrapMode: Text.Wrap
            }
        }
    }
}
