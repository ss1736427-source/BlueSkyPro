import QtQuick

Item {
    id: root
    implicitWidth: 28
    implicitHeight: 28

    property color glyphColor: "#32FFFF"
    property bool active: false
    signal clicked()

    Rectangle {
        anchors.fill: parent
        color: menuMouse.containsMouse && root.enabled ? "#183243" : "transparent"
        border.color: root.active || menuMouse.pressed ? root.glyphColor : "transparent"
        border.width: 1
        radius: 3
    }

    // Draw the system-tools glyph as geometry so it renders identically
    // regardless of the installed font or Qt Design Studio glyph fallback.
    Column {
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        spacing: 3
        Repeater {
            model: 3
            delegate: Rectangle {
                width: 12
                height: 1
                color: root.glyphColor
            }
        }
    }

    MouseArea {
        id: menuMouse
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        anchors.fill: parent
        onClicked: root.clicked()
    }
}
