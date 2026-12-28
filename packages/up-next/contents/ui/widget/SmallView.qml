import QtQuick

// 1x1: today and its next events. With nothing left today, the next day that
// has events takes their place, under its own name.
Item {
    id: view

    property var face
    readonly property real _margin: 18 * face.u
    readonly property bool _hasToday: face.today.length > 0
    readonly property bool _empty: face.upcoming.length === 0

    DayHeader { x: view._margin; width: view.width - 2 * x; face: view.face }

    EventList {
        x: view._margin
        width: view.width - 2 * x
        height: view.height
        face: view.face
        // Only one day: the rest of the week is the wide layout's.
        days: view._hasToday ? view.face.upcoming.slice(0, 1) : view.face.laterDays.slice(0, 1)
        bareFirst: view._hasToday
        firstY: (view._hasToday ? 72 : 88) * view.face.u
    }
    EmptyNote {
        visible: view.face.ready && view._empty
        face: view.face
        x: view._margin
        y: 72 * view.face.u
        width: view.width - 2 * x
        text: i18n("No upcoming events")
    }
}
