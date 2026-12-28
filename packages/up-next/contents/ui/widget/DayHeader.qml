import QtQuick

// Today, at the top left of every layout: the weekday over the big day number.
Item {
    id: header

    property var face
    readonly property real u: face.u

    DayLabel {
        face: header.face
        baseY: 28 * header.u
        width: header.width
        text: header.face.locale.dayName(header.face.now.getDay(), Locale.LongFormat)
            .toLocaleUpperCase(header.face.locale.name.replace("_", "-"))
        color: header.face.styleColors.dateWeekday
        opacity: 1
    }
    Text {
        y: header.face.px(61 * header.u) - baselineOffset
        text: header.face.now.getDate()
        font: header.face.type.eventDate
        color: header.face.styleColors.foreground
        opacity: header.face.type.emphasis
    }
}
