import QtQuick
import org.kde.plasma.workspace.calendar 2.0 as PlasmaCalendar
import org.kde.plasma.plasma5support as P5Support
import "eventInfo.js" as EventInfo

// The upcoming events, day by day, for the widgets that only show events
// (Events, Up Next). No UI: a widget makes one and hands `days` / `upcoming`
// and `now` to its face.
//
//     EventSource {
//         id: source
//         enabledPlugins: plasmoid.configuration.enabledCalendarPlugins
//         useHelper: plasmoid.configuration.useAkonadiHelper
//     }
//
// `days` has one entry per day from today, `daysAhead` of them, empty days
// included: { date, offset, events }. offset 0 is today. `upcoming` is the
// same list without the events that are over and the days left empty.
//
// An event: { title, color, allDay, timed, start, end, dayStart, dayEnd, kind,
//             description, meetingName, meetingUrl, place, tentative, details }
//   color          "#rrggbb", the calendar's (or a colour for its type)
//   start / end    Date, of the whole event
//   dayStart/End   Date, the part of it that falls on this day
//   meetingUrl     the video call's link, or ""
//   place          its host ("meet.google.com"), else the location, or ""
//   details        the helper's record (location, attendees, ...), or null
//   tentative      an invitation the user hasn't accepted (needs the helper)
//   timed          it has a start and end time, even if it is allDay here
// An event over several days is in each of them; on a day it fills it is allDay.
//
// The calendar widget has its own copy of the loading below, tied to the month
// it shows (see AGENTS.md, Calendar event integration).
Item {
    id: source
    visible: false

    property var enabledPlugins: []
    // Reads participants, location and the call link from Akonadi (see akonadi_events.py).
    property bool useHelper: false
    // The current and the next month are loaded, so up to 28 days is safe.
    property int daysAhead: 14
    // Keep `now` right to the minute, for a widget that draws the current time.
    // Off, `now` only moves when an event starts or ends, and at midnight.
    property bool minuteTicks: false

    property date now: new Date()
    property var days: []
    property var upcoming: []
    // False until the calendars have had time to answer, so a widget doesn't
    // flash its empty state on login.
    property bool ready: false

    readonly property var _typeColors: ({
        "Event": "#4B9EFF", "Todo": "#FF9500", "Journal": "#34C759", "Holiday": "#FF6B6B"
    })
    function _colorFor(ev) {
        const c = ev.eventColor ? ev.eventColor.toString() : "";
        if (c.length > 0 && c !== "#000000" && c !== "#00000000") return c;
        return _typeColors[ev.eventType] || "#0a84ff";
    }

    // ── Time ─────────────────────────────────────────────────────────────
    function _day(offset) {
        // Through the constructor, not + 86400000: a day isn't 24 h at a DST change.
        return new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset);
    }
    property real _loadedDay: 0
    // When the lists next change by themselves: an event starts or ends, or midnight.
    property real _nextChange: 0

    // A single shot at the next moment that matters, not a poll.
    Timer {
        id: tick
        onTriggered: source.refresh()
    }
    onMinuteTicksChanged: _schedule()

    // Also called on wake: a Timer doesn't count the time asleep.
    function refresh() {
        now = new Date();
        if (_day(0).getTime() !== _loadedDay) _load();
        else if (now.getTime() >= _nextChange) _rebuild();
        _schedule();
    }
    function _schedule() {
        const t = Date.now();
        let next = _nextChange > t ? _nextChange : t + 60000;
        if (minuteTicks) next = Math.min(next, (Math.floor(t / 60000) + 1) * 60000);
        // A little past it, so it can't fire just before.
        tick.interval = Math.max(500, next - t + 50);
        tick.restart();
    }

    Loader {
        source: "ResumeWatcher.qml"
        onLoaded: item.resumed.connect(source.refresh)
    }

    // ── Plasma's calendar ────────────────────────────────────────────────
    PlasmaCalendar.EventPluginsManager {
        id: plugins
        enabledPlugins: source.enabledPlugins
        onPluginsChanged: settle.restart()
    }
    // A backend only holds the days of the month it shows.
    PlasmaCalendar.Calendar {
        id: thisMonth
        days: 7; weeks: 6
        today: source.now
        Component.onCompleted: daysModel.setPluginsManager(plugins)
    }
    PlasmaCalendar.Calendar {
        id: nextMonth
        days: 7; weeks: 6
        today: source.now
        Component.onCompleted: daysModel.setPluginsManager(plugins)
    }
    Connections { target: thisMonth.daysModel; function onAgendaUpdated() { debounce.restart() } }
    Connections { target: nextMonth.daysModel; function onAgendaUpdated() { debounce.restart() } }

    // The plugins take a moment to load, then send many updates at once.
    Timer {
        id: settle
        interval: 500
        onTriggered: { source._rebuild(); source._refreshHelper(); source._schedule(); source.ready = true }
    }
    Timer {
        id: debounce
        interval: 80
        onTriggered: { source._rebuild(); source._refreshHelper(); source._schedule() }
    }

    function _load() {
        _loadedDay = _day(0).getTime();
        const n = new Date(now.getFullYear(), now.getMonth() + 1, 1);
        thisMonth.goToYearAndMonth(now.getFullYear(), now.getMonth() + 1);
        nextMonth.goToYearAndMonth(n.getFullYear(), n.getMonth() + 1);
        debounce.restart();
    }
    onDaysAheadChanged: debounce.restart()
    Component.onCompleted: { _load(); settle.start(); _schedule() }

    function _rebuild() {
        const out = [], left = [];
        const t = now.getTime();
        let next = _day(1).getTime();
        for (let o = 0; o < daysAhead; o++) {
            const d = _day(o), dayEnd = _day(o + 1);
            const model = d.getMonth() === now.getMonth() ? thisMonth.daysModel : nextMonth.daysModel;
            const raw = model.eventsForDate(d) || [];
            const events = [], seen = {};
            for (let i = 0; i < raw.length; i++) {
                const e = _event(raw[i], d, dayEnd);
                if (!e) continue;
                const key = e.title + "|" + e.start.getTime() + "|" + e.end.getTime();
                if (seen[key]) continue;
                seen[key] = true;
                events.push(e);
                if (!e.allDay) {
                    for (const edge of [e.start.getTime(), e.end.getTime()])
                        if (edge > t && edge < next) next = edge;
                }
            }
            events.sort((a, b) => a.allDay !== b.allDay ? (a.allDay ? -1 : 1)
                                  : a.dayStart - b.dayStart || a.dayEnd - b.dayEnd);
            out.push({ date: d, offset: o, events: events });
            const rest = events.filter(e => e.allDay || e.end.getTime() > t
                                            || (e.end.getTime() === e.start.getTime() && e.start.getTime() >= t));
            if (rest.length > 0) left.push({ date: d, offset: o, events: rest });
        }
        _nextChange = next;
        days = out;
        upcoming = left;
    }

    function _event(ev, dayStart, dayEnd) {
        const det = _matchDetails(ev);
        const me = det ? det.attendees.find(a => a.me) : null;
        if (me && me.status === "DECLINED") return null;
        let meeting = EventInfo.findMeeting((det ? det.meetingUrl + "\n" + det.location + "\n" : "") + ev.description);
        // http(s) only: the link comes from whoever sent the invitation, and a click opens it.
        if (!meeting && det && /^https?:\/\//i.test(det.meetingUrl)) meeting = { id: "link", name: "", url: det.meetingUrl };
        const start = new Date(ev.startDateTime.getTime());
        const end = ev.endDateTime && ev.endDateTime.getTime() > start.getTime()
            ? new Date(ev.endDateTime.getTime()) : new Date(start.getTime());
        // Ended exactly at this midnight: it belongs to the day before.
        if (!ev.isAllDay && end > start && end <= dayStart) return null;
        const url = meeting ? meeting.url : "";
        const host = /^https?:\/\/([^\/?#:]+)/i.exec(url);
        return {
            title: ev.title || "",
            color: _colorFor(ev),
            allDay: ev.isAllDay || (start <= dayStart && end >= dayEnd),
            timed: !ev.isAllDay,
            start: start, end: end,
            dayStart: start < dayStart ? dayStart : start,
            dayEnd: end > dayEnd ? dayEnd : end,
            kind: EventInfo.kind({ title: ev.title, description: ev.description, eventType: ev.eventType, meeting: meeting }),
            description: ev.description || "",
            meetingName: meeting ? meeting.name : "",
            details: det,
            meetingUrl: url,
            place: host ? host[1].replace(/^www\./, "") : (det ? det.location.split("\n")[0] : ""),
            tentative: !!me && (me.status === "NEEDS-ACTION" || me.status === "TENTATIVE")
        };
    }

    // ── Optional details from Akonadi ────────────────────────────────────
    // Why it didn't work: "python", "unsupported-backend", "no-database", "failed"; else "".
    property string helperError: ""
    property var _helperByTitle: ({})
    property int _helperRun: 0
    readonly property string _helperPath:
        Qt.resolvedUrl("../../helpers/akonadi_events.py").toString().replace(/^file:\/\//, "")

    P5Support.DataSource {
        id: helper
        engine: "executable"
        onNewData: (cmd, data) => {
            disconnectSource(cmd);
            let res = null;
            try { res = JSON.parse(data["stdout"] || "") } catch (e) {}
            source.helperError = !res ? (data["exit code"] === 127 ? "python" : "failed") : res.ok ? "" : res.error;
            const byTitle = {};
            if (res && res.ok) {
                for (const r of res.events) {
                    const k = r.title.trim().toLowerCase();
                    (byTitle[k] = byTitle[k] || []).push(r);
                }
            }
            source._helperByTitle = byTitle;
            source._rebuild();
            source._schedule();
        }
    }
    onUseHelperChanged: { _refreshHelper(); debounce.restart() }

    function _refreshHelper() {
        if (!useHelper) { _helperByTitle = ({}); helperError = ""; return }
        // The counter keeps each run a new command, so the engine runs it again.
        helper.connectSource("python3 '" + _helperPath.replace(/'/g, "'\\''")
            + "' --from " + _day(0).getTime() + " --to " + _day(daysAhead).getTime() + " #" + (++_helperRun));
    }

    // The same title and start or, for a repeating event, the same time of day.
    function _matchDetails(ev) {
        const list = _helperByTitle[(ev.title || "").trim().toLowerCase()];
        if (!list) return null;
        let recurring = null;
        for (const r of list) {
            if (r.start === ev.startDateTime.getTime()) return r;
            if (!r.recurring || recurring) continue;
            const a = new Date(r.start), b = ev.startDateTime;
            if (r.allDay ? ev.isAllDay : (a.getHours() === b.getHours() && a.getMinutes() === b.getMinutes()))
                recurring = r;
        }
        return recurring;
    }
}
