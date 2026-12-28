import QtQuick

// An event: a pill, the title and the time, all in the calendar's colour, on a
// faint wash of the same colour. The wash is the colour made transparent
// (not a separate fill), so it works the same over glass and over a solid
// background.
Item {
    id: card

    property string title: ""
    // "4:30" with its "PM", and the end under it when there is one. A label
    // with no suffix ("All day", "Wed 7") is drawn as it is.
    property string timeLabel: ""
    property string timeSuffix: ""
    property string endLabel: ""
    property string endSuffix: ""
    property color pillColor: "#FF6B6B"
    // Fonts from the widget's MacOSType: `label` for the title, `caption` for the times.
    property font titleFont
    property font timeFont
    // Strength of the wash at rest, hovered and pressed (colors.eventCard*Opacity).
    property real tintOpacity: 0.20
    property real tintHoverOpacity: 0.26
    property real tintPressOpacity: 0.32

    signal clicked()

    readonly property real fontSize: titleFont.pixelSize
    readonly property real _pad: Math.round(height * 0.18)
    // The "PM" is a smaller size of the same line.
    readonly property int _suffixPx: Math.round(timeFont.pixelSize * 0.8)

    function _rich(label, suffix) {
        return suffix === "" ? label
            : label + "<span style=\"font-size:" + card._suffixPx + "px\">" + suffix + "</span>"
    }

    // Room for two lines of title (and the two stacked times), more if the
    // title is longer: it wraps to two lines, then ends in "…".
    // False while a window has focus (MacOSColors.showMotion): no hover wash.
    property bool hoverActive: true

    readonly property real _vPad: Math.round(fontSize * 0.6)
    implicitHeight: Math.max(Math.round(fontSize * 3.3),
                             Math.ceil(titleText.implicitHeight + 2 * _vPad))

    Rectangle {
        anchors.fill: parent
        radius: Math.round(card.height * 0.25)
        color: card.pillColor
        opacity: mouseArea.pressed ? card.tintPressOpacity
               : mouseArea.containsMouse ? card.tintHoverOpacity : card.tintOpacity
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    Rectangle {
        id: pill
        x: card._pad
        y: card._pad
        width: 3
        height: parent.height - 2 * card._pad
        radius: 1.5
        color: card.pillColor
    }

    Text {
        id: titleText
        anchors.left: pill.right
        anchors.leftMargin: 8
        anchors.right: times.left
        anchors.rightMargin: 6
        anchors.verticalCenter: parent.verticalCenter
        text: card.title
        color: card.pillColor
        font: card.titleFont
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    Column {
        id: times
        anchors.right: parent.right
        anchors.rightMargin: card._pad + 2
        anchors.verticalCenter: parent.verticalCenter

        Text {
            anchors.right: parent.right
            textFormat: Text.RichText
            text: card._rich(card.timeLabel, card.timeSuffix)
            color: card.pillColor
            font: card.timeFont
        }
        Text {
            anchors.right: parent.right
            visible: card.endLabel !== ""
            textFormat: Text.RichText
            text: card._rich(card.endLabel, card.endSuffix)
            color: card.pillColor
            font: card.timeFont
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: card.hoverActive
        cursorShape: Qt.PointingHandCursor
        onClicked: card.clicked()
    }
}
