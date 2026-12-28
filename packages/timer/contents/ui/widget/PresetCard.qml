import QtQuick

Item {
    id: card

    property string label: ""
    property color pillColor: "#4ECDC4"
    property color textColor: "#ffffff"
    // The widget's MacOSType `body` font.
    property font textFont
    readonly property real fontSize: textFont.pixelSize
    property color cardBg: "#ffffff"
    property real cardBgOpacity: 0.10
    property real cardHoverOpacity: 0.17
    property real cardPressOpacity: 0.22
    property bool active: true
    // False while a window has focus (MacOSColors.showMotion): no hover wash.
    property bool hoverActive: true

    signal clicked()

    readonly property real _pad: Math.round(height * 0.22)

    implicitHeight: Math.round(fontSize * 2.8)

    opacity: card.active ? 1.0 : 0.35
    Behavior on opacity { NumberAnimation { duration: 150 } }

    Rectangle {
        id: cardBgRect
        anchors.fill: parent
        radius: Math.round(card.height * 0.25)
        color: card.cardBg
        opacity: mouseArea.pressed
            ? card.cardPressOpacity
            : (mouseArea.containsMouse ? card.cardHoverOpacity : card.cardBgOpacity)
        Behavior on opacity { NumberAnimation { duration: 100 } }
    }

    Text {
        anchors.left: parent.left
        anchors.leftMargin: card._pad + 3 + 6
        anchors.verticalCenter: parent.verticalCenter
        text: card.label
        color: card.textColor
        font: card.textFont
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: card.active
        hoverEnabled: card.hoverActive
        onClicked: card.clicked()
    }
}
