import QtQuick

// "4 more events", after a short bar for each calendar (up to three) they are in.
Item {
    id: more

    property var face
    property var events: []

    // The calendar with the most of them first, as in Apple's.
    readonly property var _colors: {
        const count = {}
        for (const e of events) count[e.color] = (count[e.color] || 0) + 1
        return Object.keys(count).sort((a, b) => count[b] - count[a]).slice(0, 3)
    }

    height: 13 * face.u

    Repeater {
        model: more._colors
        Rectangle {
            required property var modelData
            required property int index
            x: more.face.px((3 + 5.5 * index) * more.face.u)
            width: more.face.px(2.5 * more.face.u)
            height: more.height
            radius: width / 2
            color: more.face.styleColors.eventInk(modelData)
        }
    }
    Text {
        x: (3 + 5.5 * more._colors.length) * more.face.u
        y: more.face.px(10 * more.face.u) - baselineOffset
        width: more.width - x
        elide: Text.ElideRight
        text: i18np("%1 more event", "%1 more events", more.events.length)
        font: more.face.type.eventTitle
        color: more.face.styleColors.foreground
        opacity: more.face.type.tertiary
    }
}
