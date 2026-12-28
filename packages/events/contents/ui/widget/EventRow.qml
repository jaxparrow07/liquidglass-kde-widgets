import QtQuick
import "../components"
import "../components/eventFormat.js" as EventFormat

// One event: a bar and a wash in its colour, the title with the place under it,
// and the start over the end time on the right. Diagonal stripes mark an
// invitation that hasn't been accepted.
Item {
    id: row

    property var event
    property QtObject styleColors
    property string family: ""
    property real base: 10
    property bool h24: false

    signal clicked()
    // The video call line was clicked.
    signal joinClicked()

    readonly property real u: base / 10
    function pt(v) { return Math.round(v * u) }

    readonly property color ink: styleColors.eventInk(event.color)
    readonly property bool hasCall: event.meetingUrl !== ""
    readonly property bool hasEnd: !event.allDay && event.dayEnd > event.dayStart
    // Baselines of the two lines, from the row's top.
    readonly property real line1: pt(15)
    readonly property real line2: pt(28)

    MacOSType { id: type; family: row.family; base: row.base }
    // The AM / PM is set smaller.
    MacOSType { id: suffixType; family: row.family; base: row.base * 0.85 }

    // The `eventTime` role with its digits all as wide as each other, so the
    // times line up under one another, or with extra tracking. Features can't be
    // added to a role set through `font:`, so it is taken apart.
    component DetailText: Text {
        id: detail
        property font role: type.eventTime
        property real tracking: 0
        textFormat: Text.PlainText
        color: row.ink
        font.family: role.family
        font.pixelSize: role.pixelSize
        font.weight: role.weight
        font.letterSpacing: role.letterSpacing + tracking
        // Through a Binding, so that Qt older than 6.6 only warns.
        Binding { target: detail; property: "font.features"; value: ({ "trak": 0, "tnum": 1 }) }
    }

    // A time with its AM / PM, right-aligned at `right`, on a baseline.
    component TimeText: Row {
        id: time
        property var clock: ({ time: "", suffix: "" })
        property real lineY: 0
        y: lineY - digits.baselineOffset
        anchors.right: parent.right
        // Less the tracking Qt adds after the last letter.
        anchors.rightMargin: row.pt(6) - type.eventTime.letterSpacing
        DetailText {
            id: digits
            text: time.clock.time
        }
        DetailText {
            y: digits.baselineOffset - baselineOffset
            visible: text !== ""
            text: time.clock.suffix
            role: suffixType.eventTime
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: 6 * row.u
        color: row.styleColors.eventWash(row.event.color)
        opacity: area.containsMouse ? row.styleColors.eventRowHoverOpacity
                                    : row.styleColors.eventRowOpacity
        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
    }

    // Painted once per size and colour.
    Loader {
        anchors.fill: parent
        active: row.event.tentative
        sourceComponent: Canvas {
            id: stripes
            readonly property color wash: row.styleColors.eventWash(row.event.color)
            opacity: row.styleColors.eventStripeOpacity
            onWashChanged: requestPaint()
            onWidthChanged: requestPaint()
            onHeightChanged: requestPaint()
            onPaint: {
                const c = getContext("2d"), u = row.u, r = 6 * u
                c.reset()
                c.beginPath()
                c.roundedRect(0, 0, width, height, r, r)
                c.clip()
                c.fillStyle = wash
                c.beginPath()
                // Every 9 pt along the row, half stripe, half gap, at 45°.
                for (let x = 1.75 * u; x < width + height; x += 9 * u) {
                    c.moveTo(x, 0)
                    c.lineTo(x + 4.5 * u, 0)
                    c.lineTo(x + 4.5 * u - height, height)
                    c.lineTo(x - height, height)
                    c.closePath()
                }
                c.fill()
            }
        }
    }

    Rectangle {
        x: row.pt(5)
        y: row.pt(5)
        width: 3 * row.u
        height: parent.height - 2 * y
        radius: width / 2
        color: row.ink
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: row.styleColors.showMotion
        onClicked: row.clicked()
    }

    Text {
        id: title
        x: row.pt(12)
        y: row.line1 - baselineOffset
        width: startTime.x - x - row.pt(9)
        elide: Text.ElideRight
        text: row.event.title
        textFormat: Text.PlainText
        maximumLineCount: 1
        font: type.eventTitle
        color: row.ink
    }
    TimeText {
        id: startTime
        lineY: row.line1
        clock: row.event.allDay ? { time: i18n("All day"), suffix: "" }
                                : EventFormat.clock(row.event.dayStart, row.h24)
    }
    TimeText {
        id: endTime
        visible: row.hasEnd
        opacity: type.secondary
        lineY: row.line2
        clock: row.hasEnd ? EventFormat.clock(row.event.dayEnd, row.h24) : { time: "", suffix: "" }
    }

    Item {
        id: place
        visible: row.event.place !== ""
        x: title.x
        y: row.line1 + row.pt(2)
        height: row.pt(16)
        width: Math.min(placeText.x + placeText.implicitWidth, endTime.x - x - row.pt(9))
        opacity: type.secondary

        CallIcon {
            id: icon
            visible: row.hasCall
            x: 0.9 * row.u
            y: row.line2 - parent.y - height
            u: row.u
            color: row.ink
        }
        DetailText {
            id: placeText
            x: row.hasCall ? 14.5 * row.u : 0
            y: row.line2 - parent.y - baselineOffset
            width: parent.width - x
            elide: Text.ElideRight
            text: row.event.place
            maximumLineCount: 1
            tracking: 0.28 * row.u
        }
        MouseArea {
            anchors.fill: parent
            enabled: row.hasCall
            cursorShape: Qt.PointingHandCursor
            onClicked: row.joinClicked()
        }
    }
}
