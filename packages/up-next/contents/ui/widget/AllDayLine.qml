import QtQuick
import QtQuick.Shapes

// The all-day events of a day on the timeline, in one line: a round icon for each
// calendar and kind (up to three), overlapping, then "2 all-day events", or the
// title when there is only one.
Item {
    id: line

    property var face
    property var events: []
    readonly property real u: face.u

    // [{ color, task }], without repeats.
    readonly property var _icons: {
        const out = []
        for (const e of events) {
            const task = e.kind === "task"
            if (!out.some(i => i.color === e.color && i.task === task)) out.push({ color: e.color, task: task })
        }
        return out.slice(0, 3)
    }

    height: 13 * u

    Repeater {
        model: line._icons
        Rectangle {
            id: icon
            required property var modelData
            required property int index
            x: line.face.px(6.5 * index * line.u)
            width: line.face.px(13 * line.u)
            height: width
            radius: width / 2
            color: line.face.styleColors.eventIcon(modelData.color)

            // Drawn on a 13 pt circle: a list for a task, else a calendar page.
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    scale: Qt.size(icon.width / 13, icon.width / 13)
                    strokeColor: line.face.styleColors.eventIconGlyph
                    strokeWidth: 0.8 * icon.width / 13
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg {
                        path: icon.modelData.task
                            ? "M5 4.5 H9.8 M5 6.5 H9.8 M5 8.5 H9.8 M3.1 4.5 H3.2 M3.1 6.5 H3.2 M3.1 8.5 H3.2"
                            : "M4.4 3.6 H8.6 A1 1 0 0 1 9.6 4.6 V8.6 A1 1 0 0 1 8.6 9.6 H4.4 A1 1 0 0 1 3.4 8.6 V4.6 A1 1 0 0 1 4.4 3.6 Z"
                              + " M3.4 4.4 H9.6 M3.4 4.9 H9.6 M5.2 6.7 H5.3 M6.5 6.7 H6.6 M7.8 6.7 H7.9 M5.2 8.2 H5.3 M6.5 8.2 H6.6"
                    }
                }
            }
        }
    }

    Text {
        x: (6.5 * (line._icons.length - 1) + 16) * line.u
        y: 10.25 * line.u - baselineOffset
        width: line.width - x
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: line.events.length === 1 ? line.events[0].title
            : i18np("%1 all-day event", "%1 all-day events", line.events.length)
        font: line.face.type.eventTitle
        color: line.face.styleColors.foreground
        opacity: line.face.type.emphasis
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: line.face.openEvents(line.events)
    }
}
