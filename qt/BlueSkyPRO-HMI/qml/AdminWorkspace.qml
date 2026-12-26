import QtQuick
import QtQuick.Controls

Item {
    id: root
    property string activeSection: "Integrations"
    signal exitRequested()

    readonly property color bg: Theme.adminBackgroundBottom
    readonly property color sidebar: Theme.adminPopup
    readonly property color topbar: Theme.adminField
    readonly property color card: Theme.adminCard
    readonly property color line: Theme.adminLine
    readonly property color fg: Theme.adminText
    readonly property color muted: Theme.adminMuted
    readonly property color cyan: Theme.adminAccent
    readonly property color green: Theme.adminGreen
    readonly property color amber: Theme.adminAmber

    function titleFor(key) {
        return ({
            Overview: "Обзор системы", UAVs: "БПЛА и типы", Users: "Пользователи и роли",
            Roles: "Пользователи и роли", Security: "Системное администрирование",
            Settings: "Системное администрирование", Integrations: "Внешние интеграции",
            Sync: "Данные и обработка", Documents: "Документы и соответствие",
            Audit: "Журнал аудита", Diagnostics: "Обслуживание и диагностика"
        })[key] || "Администрирование"
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: Theme.adminBackgroundTop }
            GradientStop { position: 1; color: Theme.adminBackgroundBottom }
        }
    }

    Row {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            id: navigation
            width: Math.min(252, Math.max(214, root.width * 0.20))
            height: parent.height
            color: root.sidebar
            border.color: root.line
            border.width: 1

            Column {
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    width: parent.width
                    height: 78
                    color: Theme.adminField
                    Row {
                        anchors.fill: parent
                        anchors.leftMargin: 16
                        spacing: 12
                        Item {
                            width: 30; height: parent.height
                            Text { font.family: "Roboto"; anchors.centerIn: parent; text: "◢"; color: root.cyan; font.pixelSize: 22; font.bold: false }
                        }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3
                            Text { font.family: "Roboto"; text: "BlueSky PRO"; color: root.cyan; font.pixelSize: 20; font.bold: false }
                            Text { font.family: "Roboto"; text: "A D M I N I S T R A T O R"; color: root.muted; font.pixelSize: 8 }
                        }
                    }
                }

                Flickable {
                    width: parent.width
                    height: Math.max(0, parent.height - 126)
                    clip: true
                    contentWidth: width
                    contentHeight: navItems.implicitHeight

                    Column {
                        id: navItems
                        width: parent.width
                        spacing: 0

                        Repeater {
                            model: [
                                {key:"Overview", title:"Обзор системы", glyph:"⌂", group:""},
                                {key:"UAVs", title:"БПЛА и типы", glyph:"✈", group:""},
                                {key:"Users", title:"Пользователи и роли", glyph:"♟", group:""},
                                {key:"Security", title:"Системное администрирование", glyph:"⚙", group:""},
                                {key:"Integrations", title:"Внешние интеграции", glyph:"♆", group:""},
                                {key:"Sync", title:"Данные и обработка", glyph:"▤", group:""},
                                {key:"Documents", title:"Документы и соответствие", glyph:"▣", group:""},
                                {key:"Audit", title:"Журнал аудита", glyph:"◴", group:""},
                                {key:"Diagnostics", title:"Обслуживание и диагностика", glyph:"🔧", group:""}
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: navItems.width
                                height: 50
                                color: root.activeSection === modelData.key ? Theme.adminSelected : navHover.hovered ? Theme.adminHover : "transparent"
                                border.color: root.activeSection === modelData.key ? root.cyan : "transparent"
                                radius: 5
                                HoverHandler { id: navHover }
                                Rectangle {
                                    width: 4; height: parent.height
                                    color: root.activeSection === modelData.key ? root.cyan : "transparent"
                                }
                                Row {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 10
                                    spacing: 12
                                    Text { font.family: "Roboto";
                                        width: 26
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.glyph
                                        color: root.activeSection === modelData.key ? root.cyan : "#C1D2E1"
                                        font.pixelSize: 22
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                    Text { font.family: "Roboto";
                                        width: parent.width - 54
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.title
                                        color: root.activeSection === modelData.key ? root.fg : "#D5E0EA"
                                        font.pixelSize: 12
                                        wrapMode: Text.Wrap
                                    }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.activeSection = modelData.key
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width; height: 48
                    color: Theme.adminField
                    Row {
                        anchors.centerIn: parent
                        spacing: 12
                        Text { font.family: "Roboto"; text: "‹‹"; color: root.muted; font.pixelSize: 18 }
                        Text { font.family: "Roboto"; text: "Свернуть"; color: root.muted; font.pixelSize: 11 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: navigation.width = navigation.width === 0 ? 236 : 0
                    }
                }
            }
        }

        Item {
            id: contentArea
            width: Math.max(0, root.width - navigation.width)
            height: parent.height
            clip: true

            Rectangle {
                id: adminTopBar
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 50
                color: root.topbar
                border.color: root.line
                border.width: 1

                Row {
                    anchors.fill: parent
                    anchors.leftMargin: 20
                    anchors.rightMargin: 16
                    spacing: 10
                    Text { font.family: "Roboto"; anchors.verticalCenter: parent.verticalCenter; text: "⌂"; color: root.cyan; font.pixelSize: 22 }
                    Text { font.family: "Roboto"; anchors.verticalCenter: parent.verticalCenter; text: "Администратор"; color: root.muted; font.pixelSize: 11 }
                    Text { font.family: "Roboto"; anchors.verticalCenter: parent.verticalCenter; text: "›"; color: root.muted; font.pixelSize: 18 }
                    Text { font.family: "Roboto";
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.titleFor(root.activeSection)
                        color: root.fg; font.pixelSize: 12; font.bold: false
                        elide: Text.ElideRight
                    }
                    Item { width: Math.max(0, parent.width - 620); height: 1 }
                    Text { font.family: "Roboto"; anchors.verticalCenter: parent.verticalCenter; text: "ADMINISTRATOR"; color: root.muted; font.pixelSize: 8; font.letterSpacing: 1 }
                    Rectangle {
                        width: 150; height: 34; radius: 6
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.adminSelected; border.color: root.cyan
                        Text { font.family: "Roboto"; anchors.centerIn: parent; text: "←  Выбор роли"; color: root.fg; font.pixelSize: 11; font.bold: false }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                            onClicked: root.exitRequested()
                        }
                    }
                }
            }

            Loader {
                anchors.fill: parent
                anchors.topMargin: adminTopBar.height
                active: root.activeSection === "UAVs"
                visible: active
                sourceComponent: Component {
                    UavReferenceCatalog { anchors.fill: parent }
                }
            }

            Loader {
                anchors.fill: parent
                anchors.topMargin: adminTopBar.height
                active: root.activeSection === "Integrations"
                visible: active
                sourceComponent: Component {
                    ExternalIntegrationsWorkspace { anchors.fill: parent }
                }
            }

            Flickable {
                anchors.fill: parent
                anchors.topMargin: adminTopBar.height
                visible: root.activeSection !== "Integrations" && root.activeSection !== "UAVs"
                clip: true
                contentWidth: width
                contentHeight: overviewPage.implicitHeight + 32

                Column {
                    id: overviewPage
                    x: 16; y: 16
                    width: Math.max(0, parent.width - 32)
                    spacing: 10

                    Text { font.family: "Roboto"; text: root.titleFor(root.activeSection); color: root.fg; font.pixelSize: 28; font.bold: false }
                    Text { font.family: "Roboto";
                        width: parent.width
                        wrapMode: Text.Wrap
                        text: root.activeSection === "Overview"
                            ? "Состояние служб, подключений и критических сообщений системы."
                            : "Рабочая область администратора BlueSky PRO."
                        color: root.muted; font.pixelSize: 13
                    }

                    Grid {
                        width: parent.width
                        columns: width < 680 ? 1 : 3
                        spacing: 8
                        Repeater {
                            model: [
                                {title:"Внешние интеграции", desc:"NOTAM · WX · карты · рельеф", target:"Integrations"},
                                {title:"Пользователи и роли", desc:"Учётные записи и разрешения", target:"Users"},
                                {title:"Журнал аудита", desc:"Входы, изменения и события", target:"Audit"}
                            ]
                            delegate: Rectangle {
                                required property var modelData
                                width: (overviewPage.width - (overviewPage.width < 680 ? 0 : 16)) / (overviewPage.width < 680 ? 1 : 3)
                                height: 104; radius: Theme.adminRadius; color: overviewHover.hovered ? Theme.adminHover : root.card; border.color: overviewHover.hovered ? root.cyan : root.line
                                HoverHandler { id: overviewHover }
                                Column {
                                    anchors.fill: parent; anchors.margins: 10; spacing: 6
                                    Text { font.family: "Roboto"; width: parent.width; text: modelData.title; color: root.fg; font.pixelSize: 15; font.bold: false; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
                                    Rectangle { width: parent.width; height: 1; color: Theme.adminDivider }
                                    Text { font.family: "Roboto"; width: parent.width; text: modelData.desc; color: root.muted; font.pixelSize: 12; wrapMode: Text.Wrap }
                                    Text { font.family: "Roboto"; width: parent.width; text: "Открыть  →"; color: root.cyan; font.pixelSize: 11; horizontalAlignment: Text.AlignRight }
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.activeSection = modelData.target }
                            }
                        }
                    }

                    Rectangle {
                        width: parent.width; height: statusColumn.implicitHeight + 20
                        radius: Theme.adminRadius; color: root.card; border.color: root.line
                        Column {
                            id: statusColumn
                            anchors.fill: parent; anchors.margins: 10; spacing: 6
                            Text { font.family: "Roboto"; width: parent.width; text: "СОСТОЯНИЕ СИСТЕМЫ"; color: root.cyan; font.pixelSize: 14; font.bold: false; horizontalAlignment: Text.AlignHCenter }
                            Rectangle { width: parent.width; height: 1; color: Theme.adminDivider }
                            Text { font.family: "Roboto";
                                width: parent.width; wrapMode: Text.Wrap; color: root.fg; font.pixelSize: 12
                                text: "Здесь отображаются подтверждённые статусы служб и интеграций. Непроверенные компоненты не считаются подключёнными."
                            }
                            Text { font.family: "Roboto"; text: "Статус: рабочие состояния подключаются по мере реализации"; color: root.amber; font.pixelSize: 10; wrapMode: Text.Wrap }
                        }
                    }
                }
            }
        }
    }
}
