import QtQuick

// Days with their events, as many whole rows as fit; the rest of a day becomes
// "4 more events". The first day's name is left out with `bareFirst`, when it
// is above the list already. The rows start at `firstY`.
Item {
    id: list

    property var face
    // Entries of EventSource.upcoming.
    property var days: []
    property bool bareFirst: false
    // Where the first row goes, or the rows under the first day's name.
    property real firstY: 35 * face.u
    // Rows may come this close to the widget's bottom edge.
    readonly property real lastY: height - 14 * face.u

    // [{ kind: "day" | "event" | "more", y, day / event / events }]
    readonly property var items: {
        const u = face.u, out = []
        const row = 28 * u, pitch = 32 * u, more = 13 * u, slack = 0.01
        let y = firstY
        for (let i = 0; i < days.length; i++) {
            const events = days[i].events, n = events.length
            // The most rows that leave room to say how many are missing...
            let k = n
            while (k > 0 && y + (k < n ? k * pitch + more : k * pitch - 4 * u) > lastY + slack) k--
            const says = k < n && y + k * pitch + more <= lastY + slack
            // ...but a row is worth more than the count, if it's one or the other.
            if (k === 0 && !says && y + row <= lastY + slack) k = 1
            if (k === 0 && !says) break
            if (i > 0 || !bareFirst) out.push({ kind: "day", y: y - 7 * u, day: days[i] })
            for (let j = 0; j < k; j++) out.push({ kind: "event", y: y + j * pitch, event: events[j] })
            if (k < n) {
                if (says) out.push({ kind: "more", y: y + k * pitch, events: events.slice(k) })
                break
            }
            y += k * pitch - 4 * u + 25.5 * u
        }
        return out
    }

    Repeater {
        model: list.items.filter(i => i.kind === "day")
        DayLabel {
            required property var modelData
            face: list.face
            baseY: modelData.y
            width: list.width
            text: list.face.dayTitle(modelData.day)
        }
    }
    Repeater {
        model: list.items.filter(i => i.kind === "event")
        EventRow {
            required property var modelData
            face: list.face
            event: modelData.event
            y: list.face.px(modelData.y)
            width: list.width
        }
    }
    Repeater {
        model: list.items.filter(i => i.kind === "more")
        MoreEvents {
            required property var modelData
            face: list.face
            events: modelData.events
            y: list.face.px(modelData.y)
            width: list.width
        }
    }
}
