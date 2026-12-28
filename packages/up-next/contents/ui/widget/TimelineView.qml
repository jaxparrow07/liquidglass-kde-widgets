import QtQuick

// 2x2 and 2x4: the hours, in two columns.
//
// What the columns hold, inferred from Apple's widget:
//
// - `need` is the hours from the current one to the end of today's last event,
//   or, if that doesn't fit, to where the last one starts: an event that runs on
//   past the column is cut off there, and doesn't take tomorrow's place.
// - If they fit in one column (hours at least 40 pt apart), today is on the
//   left and tomorrow on the right, under its own name. Today shows
//   enough hours that they are at most 66 pt apart (4 in the large widget, 9 in the
//   tall one), ending with the last event or half a column after now, whichever
//   is later; so at 10:33 with an event until 11:30, it is 8 to 12. Tomorrow
//   starts at 9, hours 38 pt apart, and moves to where its events are: to
//   midnight for one that runs on from today.
// - All-day events are one line under the date, and the hours start lower.
// - If they don't, today runs down the left column and on into the right one,
//   half of `need` in each, the hour at the break in both: at 12:32 AM with an
//   event until 6 PM, 12 to 9 and 9 to 6 in the tall widget. The large one has
//   room for 7 hours a column (at least 30.5 pt apart), so there it stops
//   at 2 PM, and the events after that are counted: "2 more events".
//
// A column never crosses midnight: near the end of the day it starts earlier
// instead. Hours are the clock's, so a day with a DST change is still 24.
Item {
    id: view

    property var face
    readonly property real u: face.u
    readonly property real _margin: 18 * u
    readonly property real _column: (width - 2 * _margin - 8 * u) / 2

    // Everything here depends on the events, the hour and the size, never on
    // the minute: only the now line moves with that.
    readonly property var plan: {
        const today = face.today, hour = face.nowHour
        const timed = today.filter(_timed), whole = today.filter(e => !_timed(e))
        let last = timed.reduce((m, e) => Math.max(m, Math.ceil(_end(e))), hour)
        const need = last - hour
        // Where the hours start and end under the date.
        const end = height - 26 * u, top = (whole.length > 0 ? 102.25 : 86.5) * u
        const fewest = Math.max(1, Math.ceil((end - 86.5 * u) / (66 * u)))
        const room = Math.floor((end - 86.5 * u) / (40 * u))
        if (need > room)
            last = timed.reduce((m, e) => Math.max(m, Math.floor(_start(e)) + 1), hour)

        if (last - hour <= room) {
            const need = last - hour
            const n = Math.min(24, Math.max(fewest, need))
            const to = Math.min(24, Math.max(last, hour + Math.ceil(n / 2)))
            const from = Math.max(0, to - n)
            const left = _columnPlan(timed, from, n, top, end, timed)
            left.whole = whole
            left.wholeY = 69.5 * u
            left.now = true
            return [left, _tomorrow(end)]
        }
        const n = Math.min(12, Math.max(fewest, Math.min(Math.ceil(need / 2), Math.floor((end - top) / (30.5 * u)))))
        const from = Math.max(0, Math.min(hour, 24 - 2 * n))
        const beyond = timed.filter(e => _start(e) >= from + 2 * n)
        const stop = beyond.length > 0 ? end - 13.5 * u : end
        // Past events are drawn too while their hours are on show.
        const all = face.days.length > 0 ? face.days[0].events.filter(_timed) : []
        const left = _columnPlan(all, from, n, top, stop, [])
        const right = _columnPlan(all, from + n, n, top, stop, [])
        right.more = beyond
        left.whole = whole
        left.wholeY = 69.5 * u
        left.now = right.now = true
        return [left, right]
    }

    // On the hours, not in the all-day line: also one that fills the day because
    // it runs through it.
    function _timed(e) { return !e.allDay || e.timed === true }

    // Hours into the day at which the event starts and ends on it.
    function _start(e) { return e.dayStart.getHours() + e.dayStart.getMinutes() / 60 }
    function _end(e) {
        if (e.dayEnd.getDate() !== e.dayStart.getDate()) return 24
        return Math.max(_start(e), e.dayEnd.getHours() + e.dayEnd.getMinutes() / 60)
    }

    function _tomorrow(end) {
        const day = face.days.length > 1 ? face.days[1] : null
        const events = day ? day.events : []
        const timed = events.filter(_timed), whole = events.filter(e => !_timed(e))
        const top = (whole.length > 0 ? 65.25 : 49.5) * u
        let n = Math.max(1, Math.min(24, Math.round((end - top) / (38.4 * u))))
        let from = 9
        if (timed.length > 0) {
            const first = Math.floor(Math.min(...timed.map(_start)))
            const last = Math.ceil(Math.max(...timed.map(_end)))
            if (last > from + n) from = Math.min(first, last - n)
            from = Math.min(from, first)
            // A little tighter, if that is what shows them all.
            if (last - from <= Math.floor((end - top) / (30.5 * u))) n = Math.max(n, last - from)
        }
        from = Math.max(0, Math.min(from, 24 - n))
        const out = _columnPlan(timed, from, n, top, end, timed)
        out.day = day
        out.whole = whole
        out.wholeY = 34.5 * u
        return out
    }

    // `counted`: the events to count under the column when it doesn't reach them.
    function _columnPlan(events, from, n, top, end, counted) {
        const more = counted.filter(e => _start(e) >= from + n || (_end(e) <= from && _start(e) < from))
        const bottom = more.length > 0 ? end - 13.5 * u : end
        const step = (bottom - top) / n
        return { from: from, count: n, top: top, step: step, more: more, whole: [], wholeY: 0,
                 day: null, now: false, blocks: _blocks(events, from, n, top, step) }
    }

    // Where the events go, side by side where they would overlap. Each:
    // { event, y, height, lane, lanes, cutTop, cutBottom }
    function _blocks(events, from, n, top, step) {
        const to = from + n, least = 19 * u, floor = top + n * step - 0.5 * u
        const out = []
        for (const e of events) {
            const s = _start(e), t = _end(e)
            if (s >= to || (t <= from && !(t === s && s === from))) continue
            const cutTop = s < from || e.start < e.dayStart, cutBottom = t > to || e.end > e.dayEnd
            let y = top + (Math.max(s, from) - from) * step + (cutTop ? 0 : 1.25 * u)
            let b = Math.max(y + least, top + (Math.min(t, to) - from) * step - 0.5 * u)
            if (b > floor) { b = floor; y = Math.min(y, b - least) }
            out.push({ event: e, y: y, height: b - y, lane: 0, lanes: 1,
                       cutTop: cutTop, cutBottom: cutBottom })
        }
        out.sort((a, b) => a.y - b.y || b.height - a.height)
        let group = [], ends = [], reach = -1
        const close = () => { for (const g of group) g.lanes = ends.length }
        for (const b of out) {
            if (b.y >= reach) { close(); group = []; ends = [] }
            let lane = ends.findIndex(v => v <= b.y)
            if (lane < 0) lane = ends.length
            ends[lane] = b.y + b.height
            b.lane = lane
            group.push(b)
            reach = Math.max(reach, b.y + b.height)
        }
        close()
        return out
    }

    DayHeader { x: view._margin; width: view._column; face: view.face }

    Repeater {
        model: view.plan
        TimelineColumn {
            required property var modelData
            required property int index
            face: view.face
            plan: modelData
            x: view._margin + index * (view._column + 8 * view.u)
            width: view._column
            height: view.height
        }
    }
}
