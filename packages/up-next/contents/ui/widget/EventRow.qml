import QtQuick
import "../components/eventFormat.js" as EventFormat

// An event in a list: its title over its time.
EventSurface {
    id: row

    height: 28 * face.u

    Text {
        x: row.textX
        y: 11.75 * row.face.u - baselineOffset
        width: row.width - x - 3 * row.face.u
        text: row.event.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        font: row.face.type.eventTitle
        color: row.ink
    }
    Text {
        x: row.textX
        y: 23.75 * row.face.u - baselineOffset
        width: row.width - x - 3 * row.face.u
        // Rich text doesn't elide.
        clip: true
        textFormat: Text.RichText
        text: row.event.allDay ? i18n("All day")
            : EventFormat.rangeRich(row.event.start, row.event.end, row.face.h24, row.face.suffixPx)
        font: row.face.type.eventTime
        color: row.ink
        opacity: row.face.type.secondary
    }
}
