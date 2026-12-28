import QtQuick

// 2x1: today on the left, the days after it on the right.
Item {
    id: view

    property var face
    readonly property real _margin: 18 * face.u
    readonly property real _column: (width - 2 * _margin - 16 * face.u) / 2

    DayHeader { x: view._margin; width: view._column; face: view.face }

    EventList {
        x: view._margin
        width: view._column
        height: view.height
        face: view.face
        days: view.face.today.length > 0 ? view.face.upcoming.slice(0, 1) : []
        bareFirst: true
        firstY: 72 * view.face.u
    }
    EmptyNote {
        visible: view.face.ready && view.face.today.length === 0
        face: view.face
        x: view._margin
        y: 72 * view.face.u
        width: view._column
        text: view.face.days.length > 0 && view.face.days[0].events.length > 0
            ? i18n("No more events today") : i18n("No events today")
    }

    EventList {
        x: view.width - view._margin - view._column
        width: view._column
        height: view.height
        face: view.face
        days: view.face.laterDays
    }
    EmptyNote {
        visible: view.face.ready && view.face.laterDays.length === 0
        face: view.face
        x: view.width - view._margin - view._column
        width: view._column
        height: view.height
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        text: i18n("No upcoming events")
    }
}
