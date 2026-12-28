import QtQuick
import "../components"
import "../components/eventFormat.js" as EventFormat

// The upcoming events, day by day: a heading per day with its events under it,
// as in Apple's large Calendar "Events" widget. The height decides how many fit.
// Only whole rows are drawn; what is left of the last day becomes a line
// ("3 more events") when there is room for that.
//
// Lengths are in Apple's points times `u`, measured from screenshots of a
// 344 pt wide widget.
Item {
    id: face

    // An EventSource, or anything with its `upcoming`, `now` and `ready`.
    property var source
    property QtObject styleColors
    // SF Pro Display, and the variable SF Pro for the day headings.
    property string family: ""
    property string headerFamily: ""

    // An event's video call line was clicked. A click anywhere else on it opens its details.
    signal joinRequested(var event)

    // The text grows with the width, up to a widget as wide as it is tall. Wider
    // than that, it stays Apple's size or what the height allows, so a wide and
    // short widget gets more rows, not huge ones. Never too small to read.
    readonly property real base: Math.max(9, Math.min(width / 34.4,
        Math.max(height / 34.4, Math.min(10, height / 16.4))))
    readonly property real u: base / 10
    function pt(v) { return Math.round(v * u) }

    readonly property var upcoming: source && source.upcoming ? source.upcoming : []
    readonly property bool h24: EventFormat.uses24h(Qt.locale())

    readonly property real topHeading: pt(37)   // tile top to the first row
    readonly property real heading: pt(35)      // a day's last row to the next day's first
    readonly property real rowHeight: pt(36)
    readonly property real rowGap: pt(4)
    readonly property real moreGap: pt(6)
    readonly property real moreHeight: pt(13)
    readonly property real sideMargin: pt(18)

    // What fits, as "events|1 when a more line follows". A string, so that
    // resizing only rebuilds the list when the answer changes.
    readonly property string fit: {
        // Apple keeps 18 pt free under the last row; a little less is allowed,
        // or rounding would drop a row that fits exactly.
        const limit = height - 14 * u
        // The small "more" line may sit lower, rather than events going unmentioned.
        const moreLimit = height - 10 * u
        let y = 0, shown = 0, more = 0
        for (let d = 0; d < upcoming.length; d++) {
            const n = upcoming[d].events.length
            y += d === 0 ? topHeading : heading
            let k = 0
            while (k < n) {
                const next = y + (k > 0 ? rowGap : 0) + rowHeight
                // The first event is always there, however small the widget.
                if (next > limit && shown > 0) break
                y = next
                k++
                shown++
            }
            if (k < n) {
                if (k > 0 && y + moreGap + moreHeight <= moreLimit) more = 1
                break
            }
        }
        return shown + "|" + more
    }

    // The fitted list, flat: { kind: "day" | "event" | "more", … }.
    readonly property var entries: {
        const parts = fit.split("|")
        let left = parseInt(parts[0])
        const out = []
        for (let d = 0; d < upcoming.length && left > 0; d++) {
            const day = upcoming[d]
            const n = Math.min(left, day.events.length)
            out.push({ kind: "day", first: d === 0, day: day })
            for (let i = 0; i < n; i++)
                out.push({ kind: "event", first: i === 0, event: day.events[i] })
            left -= n
            if (left === 0 && parts[1] === "1")
                out.push({ kind: "more", count: day.events.length - n, event: day.events[n] })
        }
        return out
    }

    function dayLabel(day) {
        const text = day.offset === 1 ? i18n("Tomorrow")
            : Qt.locale().toString(day.date, "dddd, d MMM")
        return text.toLocaleUpperCase()
    }

    MacOSType { id: type; family: face.family; base: face.base }
    // The details' title and small print.
    MacOSType { id: titleType; family: face.family; base: face.base * 1.25 }
    MacOSType { id: captionType; family: face.family; base: face.base * 0.9 }
    MacOSType { id: headerType; family: face.headerFamily; base: face.base }

    Column {
        x: face.sideMargin
        width: parent.width - 2 * face.sideMargin
        opacity: details.open ? 0 : 1
        visible: opacity > 0
        enabled: !details.open
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Repeater {
            model: face.entries

            Loader {
                id: slot
                required property var modelData
                width: parent.width
                sourceComponent: modelData.kind === "event" ? eventEntry
                               : modelData.kind === "day" ? dayEntry : moreEntry

                Component {
                    id: dayEntry
                    Item {
                        height: slot.modelData.first ? face.topHeading : face.heading
                        // The role's font, taken apart: the variable font's axes
                        // can't go through `font:` (see DateFace.qml).
                        Text {
                            id: dayText
                            readonly property bool today: slot.modelData.day.offset === 0
                            y: parent.height - face.pt(9) - baselineOffset
                            width: parent.width
                            elide: Text.ElideRight
                            text: face.dayLabel(slot.modelData.day)
                            textFormat: Text.PlainText
                            color: today ? face.styleColors.dateWeekday : face.styleColors.foreground
                            opacity: today ? 1 : headerType.tertiary
                            // The variable file only has ASCII ("SÁBADO" is drawn whole in SF Pro Display).
                            font.family: /^[\x20-\x7e]*$/.test(text) ? headerType.eventDay.family : type.family
                            font.pixelSize: headerType.eventDay.pixelSize
                            font.weight: headerType.eventDay.weight
                            font.letterSpacing: headerType.eventDay.letterSpacing
                            Binding { target: dayText; property: "font.variableAxes"; value: headerType.eventDayAxes }
                            Binding { target: dayText; property: "font.features"; value: ({ "trak": 0 }) }
                        }
                    }
                }

                Component {
                    id: eventEntry
                    Item {
                        height: face.rowHeight + (slot.modelData.first ? 0 : face.rowGap)
                        EventRow {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: face.rowHeight
                            event: slot.modelData.event
                            styleColors: face.styleColors
                            family: face.family
                            base: face.base
                            h24: face.h24
                            onClicked: details.showEvent(slot.modelData.event)
                            onJoinClicked: face.joinRequested(slot.modelData.event)
                        }
                    }
                }

                Component {
                    id: moreEntry
                    Item {
                        height: face.moreGap + face.moreHeight
                        Rectangle {
                            x: face.pt(5)
                            y: face.moreGap
                            width: 3 * face.u
                            height: face.moreHeight
                            radius: width / 2
                            color: face.styleColors.eventInk(slot.modelData.event.color)
                        }
                        Text {
                            x: face.pt(12)
                            y: face.pt(16) - baselineOffset
                            width: parent.width - x
                            elide: Text.ElideRight
                            text: i18np("%1 more event", "%1 more events", slot.modelData.count)
                            font: type.eventMore
                            color: face.styleColors.foreground
                            opacity: type.tertiary
                        }
                    }
                }
            }
        }
    }

    Text {
        anchors.centerIn: parent
        width: parent.width - 2 * face.sideMargin
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        visible: face.source !== null && face.source !== undefined
                 && face.source.ready && face.upcoming.length === 0 && !details.open
        text: i18n("No upcoming events")
        font: type.eventMore
        color: face.styleColors.foreground
        opacity: type.quaternary
    }

    readonly property alias details: details
    EventDetails {
        id: details
        anchors.fill: parent
        styleColors: face.styleColors
        useInk: true
        margin: face.sideMargin
        spacing: face.pt(6)
        base: face.base
        titleFont: titleType.eventTitle
        labelFont: type.eventTitle
        bodyFont: type.eventTime
        captionFont: captionType.eventTime
        helperError: face.source && face.source.helperError ? face.source.helperError : ""
    }
}
