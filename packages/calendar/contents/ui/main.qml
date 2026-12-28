import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.workspace.calendar 2.0 as PlasmaCalendar
import org.kde.plasma.plasma5support as P5Support
import "components"
import "components/eventInfo.js" as EventInfo
import "widget"

PlasmoidItem {
    id: root

    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground
    preferredRepresentation: fullRepresentation

    WidgetActions { id: commonActions }

    // Runs a shell command and discards the result.
    P5Support.DataSource {
        id: launcher
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => disconnectSource(source)
        function run(cmd) { connectSource(cmd) }
    }

    // ── Optional details (participants, location, account) ────────────────
    // Plasma's calendar API doesn't pass these on, so when the user turns it
    // on, a small Python script (1-common/helpers/akonadi_events.py) reads
    // them from Akonadi's database. Its events are matched to the ones the
    // plugin gives us by title and time; nothing changes when it is off.
    readonly property bool useHelper: plasmoid.configuration.useAkonadiHelper
    // "" when it works (or is off); else why not: "python", "unsupported-backend",
    // "no-database" or "failed".
    property string helperError: ""
    property var _helperByTitle: ({})
    property int _helperRun: 0
    readonly property string _helperPath:
        Qt.resolvedUrl("../helpers/akonadi_events.py").toString().replace(/^file:\/\//, "")

    P5Support.DataSource {
        id: helperSource
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            disconnectSource(source);
            root._helperDone(data);
        }
    }

    onUseHelperChanged: {
        _refreshHelper();
        _scheduleRebuildEvents();
    }

    function _refreshHelper() {
        if (!useHelper) {
            helperError = "";
            _helperByTitle = ({});
            return;
        }
        var from = new Date(today.getFullYear(), today.getMonth(), today.getDate()).getTime();
        // The counter keeps each run a new command, so the engine runs it again.
        helperSource.connectSource("python3 '" + _helperPath.replace(/'/g, "'\\''")
            + "' --from " + from + " --to " + (from + 45 * 86400000) + " #" + (++_helperRun));
    }

    function _helperDone(data) {
        var res = null;
        try { res = JSON.parse(data["stdout"] || ""); } catch (e) { res = null; }
        var byTitle = {};
        if (!res) {
            helperError = data["exit code"] === 127 ? "python" : "failed";
        } else if (!res.ok) {
            helperError = res.error;
        } else {
            helperError = "";
            for (var i = 0; i < res.events.length; i++) {
                var k = res.events[i].title.trim().toLowerCase();
                (byTitle[k] = byTitle[k] || []).push(res.events[i]);
            }
        }
        _helperByTitle = byTitle;
        _doRebuildEventsModel();
    }

    // The helper's record for one of the plugin's events: the same title and
    // the same start, or, for a repeating event, the same time of day.
    function _matchDetails(ev) {
        var list = _helperByTitle[(ev.title || "").trim().toLowerCase()];
        if (!list) return null;
        var t = ev.startDateTime.getTime();
        var recurring = null;
        for (var i = 0; i < list.length; i++) {
            var r = list[i];
            if (r.start === t) return r;
            if (r.recurring && !recurring) {
                var a = new Date(r.start), b = ev.startDateTime;
                if (r.allDay ? ev.isAllDay
                             : (a.getHours() === b.getHours() && a.getMinutes() === b.getMinutes()))
                    recurring = r;
            }
        }
        return recurring;
    }

    PlasmaCore.Action {
        id: openCalendarAction
        text: i18n("Open Calendar")
        icon.name: "view-calendar"
        onTriggered: launcher.run("kstart --application org.kde.merkuro.calendar || kstart --application org.kde.korganizer")
    }
    PlasmaCore.Action {
        id: newEventAction
        text: i18n("New Event…")
        icon.name: "appointment-new"
        // Starts KOrganizer if needed, waits for its D-Bus name, then opens the editor.
        onTriggered: launcher.run("sh -c 'dbus-send --session --dest=org.freedesktop.DBus --print-reply --type=method_call /org/freedesktop/DBus org.freedesktop.DBus.NameHasOwner string:org.kde.korganizer | grep -q true || { kstart --application org.kde.korganizer; for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do sleep 1; dbus-send --session --dest=org.freedesktop.DBus --print-reply --type=method_call /org/freedesktop/DBus org.freedesktop.DBus.NameHasOwner string:org.kde.korganizer | grep -q true && break; done; }; dbus-send --session --type=method_call --dest=org.kde.korganizer /Calendar org.kde.Korganizer.Calendar.openEventEditor'")
    }
    PlasmaCore.Action {
        id: manageCalendarsAction
        text: i18n("Manage Calendars…")
        icon.name: "configure"
        onTriggered: launcher.run("kstart --application org.kde.akonadi.configdialog")
    }
    Plasmoid.contextualActions: [openCalendarAction, newEventAction, manageCalendarsAction].concat(commonActions.list)

    MacOSColors {
        id: colors
        styleMode: plasmoid.configuration.styleMode
        autoStyle: plasmoid.configuration.autoStyle
        dimInactive: plasmoid.configuration.dimInactive
        appearance: plasmoid.configuration.appearance
    }

    FontLoader {
        id: sfRegular
        source: Qt.resolvedUrl("../fonts/sf_pro_display_regular.otf")
    }

    // --- Date state ---
    property date today: new Date()
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth() // 0..11

    // First day of week: 0 = Sunday, 1 = Monday
    readonly property int firstDow: plasmoid.configuration.firstDayOfWeek

    readonly property var monthNames: ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    readonly property var weekdayShortSun: ["S", "M", "T", "W", "T", "F", "S"]
    readonly property var weekdayShortMon: ["M", "T", "W", "T", "F", "S", "S"]
    readonly property var weekdayShort: firstDow === 1 ? weekdayShortMon : weekdayShortSun

    // Column [0..6] → is this a Sat/Sun column, given the current firstDow?
    function isWeekendCol(col) {
        return firstDow === 1 ? (col === 5 || col === 6) // Mon-first: cols 5,6 = Sat,Sun
        : (col === 0 || col === 6); // Sun-first: cols 0,6 = Sun,Sat
    }

    // Precomputed day-of-month per grid slot [0..41]; 0 means empty.
    property var monthDays: []
    // Week rows the shown month really uses (4 to 6); the layout is sized to
    // these, so a short month keeps the same border as a long one.
    readonly property int weekRows: {
        let last = 0
        for (let i = 0; i < monthDays.length; i++)
            if (monthDays[i] > 0) last = i
        return Math.floor(last / 7) + 1
    }
    function rebuildMonthDays() {
        const firstOfMonth = new Date(viewYear, viewMonth, 1);
        let offset = firstOfMonth.getDay() - firstDow;
        if (offset < 0)
            offset += 7;
        const lastDay = new Date(viewYear, viewMonth + 1, 0).getDate();
        const out = new Array(42);
        for (let i = 0; i < 42; i++) {
            const day = i - offset + 1;
            out[i] = (day < 1 || day > lastDay) ? 0 : day;
        }
        monthDays = out;
    }
    onViewYearChanged: {
        rebuildMonthDays();
        _syncCalendarBackends();
        _scheduleRebuildEvents();
    }
    onViewMonthChanged: {
        rebuildMonthDays();
        _syncCalendarBackends();
        _scheduleRebuildEvents();
    }
    onFirstDowChanged: rebuildMonthDays()
    Component.onCompleted: {
        rebuildMonthDays();
        scheduleNextMidnight();
        // Delay initial event load so all three Calendar backends finish their
        // Component.onCompleted (setPluginsManager + goToYearAndMonth) first.
        initialLoadTimer.start();
    }

    Timer {
        id: initialLoadTimer
        interval: 500
        repeat: false
        onTriggered: root._scheduleRebuildEvents()
    }

    // Midnight rollover
    Timer {
        id: midnightTimer
        repeat: false
        onTriggered: {
            const n = new Date();
            root.today = n;
            if (n.getFullYear() !== root.viewYear)
                root.viewYear = n.getFullYear();
            if (n.getMonth() !== root.viewMonth)
                root.viewMonth = n.getMonth();
            root.scheduleNextMidnight();
            root._scheduleRebuildEvents();
        }
    }
    function scheduleNextMidnight() {
        const now = new Date();
        const next = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1, 0, 0, 5);
        midnightTimer.interval = Math.max(1000, next.getTime() - now.getTime());
        midnightTimer.start();
    }

    // --- How far the event list reaches ---
    // 0 = this week, 1 = 2 weeks, 2 = the current month. The entry used to be
    // 7 / 14 / 30 / 60 days at the same indexes, so a saved choice keeps its
    // meaning; anything else (the old 60 days) is the month.
    readonly property int eventRange: {
        var idx = plasmoid.configuration.eventLookaheadDays;
        return (idx >= 0 && idx <= 2) ? idx : 2;
    }
    onEventRangeChanged: _scheduleRebuildEvents()

    // --- Plasma Calendar backends ---
    PlasmaCalendar.EventPluginsManager {
        id: eventPluginsManager
        enabledPlugins: plasmoid.configuration.enabledCalendarPlugins
        onPluginsChanged: {
            // Plugins take a moment to load and push data into the backends.
            // Use the longer initialLoadTimer so we don't query before data arrives.
            initialLoadTimer.restart();
        }
    }

    // Current-month backend (also tracks viewYear/viewMonth for the grid)
    PlasmaCalendar.Calendar {
        id: calendarBackend
        days: 7
        weeks: 6
        firstDayOfWeek: root.firstDow
        today: root.today
        Component.onCompleted: {
            daysModel.setPluginsManager(eventPluginsManager);
        }
    }

    // Next-month backend, for a week that runs over the month boundary
    PlasmaCalendar.Calendar {
        id: nextMonthBackend
        days: 7
        weeks: 6
        firstDayOfWeek: root.firstDow
        today: root.today
        Component.onCompleted: {
            daysModel.setPluginsManager(eventPluginsManager);
            var d = new Date(root.viewYear, root.viewMonth + 1, 1);
            goToYearAndMonth(d.getFullYear(), d.getMonth() + 1);
        }
    }

    function _syncCalendarBackends() {
        var d1 = new Date(viewYear, viewMonth + 1, 1);
        nextMonthBackend.goToYearAndMonth(d1.getFullYear(), d1.getMonth() + 1);
    }

    // Pick the right DaysModel for a given date
    function _daysModelForDate(d) {
        var m = d.getMonth();
        var y = d.getFullYear();
        if (y === viewYear && m === viewMonth) return calendarBackend.daysModel;
        var nextD = new Date(viewYear, viewMonth + 1, 1);
        if (y === nextD.getFullYear() && m === nextD.getMonth()) return nextMonthBackend.daysModel;
        return null;
    }

    Connections {
        target: calendarBackend.daysModel
        function onAgendaUpdated() { root._scheduleRebuildEvents(); }
    }
    Connections {
        target: nextMonthBackend.daysModel
        function onAgendaUpdated() { root._scheduleRebuildEvents(); }
    }

    // Debounce rapid re-build signals
    Timer {
        id: rebuildDebounce
        interval: 80
        repeat: false
        onTriggered: {
            root._doRebuildEventsModel();
            root._refreshHelper();
        }
    }
    function _scheduleRebuildEvents() {
        rebuildDebounce.restart();
    }

    // --- Flat events model (section headers + event cards) ---
    ListModel {
        id: eventsModel
    }

    // Fallback pill colors by event type when the collection has no color set.
    // These are matched against EventDataDecorator.eventType (strings from libcalendarplugin.so).
    readonly property var _eventTypeColors: ({
        "Event":    "#4B9EFF",   // blue  — calendar events
        "Todo":     "#FF9500",   // orange — tasks / todos
        "Journal":  "#34C759",   // green  — journal entries
        "Holiday":  "#FF6B6B"    // red    — public holidays
    })

    function _pillColorFor(ev) {
        var c = ev.eventColor ? ev.eventColor.toString() : "";
        if (c.length > 0 && c !== "#000000" && c !== "#00000000") return c;
        var tc = _eventTypeColors[ev.eventType];
        return tc ? tc : "#0a84ff";
    }

    // A time as the card draws it: "4:30" and a small "PM" after it.
    function _clock(dt) {
        return { time: Qt.formatDateTime(dt, "h:mm"), suffix: Qt.formatDateTime(dt, "AP") };
    }

    function _formatWeekDate(d) {
        return Qt.formatDateTime(d, "ddd d");
    }

    function _formatUpcomingDate(d) {
        return Qt.formatDateTime(d, "MMM d");
    }

    // The details sheet's "when" line: "All day", "4:30 PM – 4:45 PM", or both
    // ends with their dates when the event runs past midnight.
    function _whenLabel(ev) {
        if (ev.isAllDay) return i18n("All day");
        var st = ev.startDateTime, en = ev.endDateTime;
        if (!en || en.getTime() <= st.getTime())
            return st.toLocaleTimeString(Qt.locale(), Locale.ShortFormat);
        var sameDay = st.getFullYear() === en.getFullYear() && st.getMonth() === en.getMonth()
                      && st.getDate() === en.getDate();
        if (sameDay)
            return i18nc("time range, from start to end", "%1 – %2",
                         st.toLocaleTimeString(Qt.locale(), Locale.ShortFormat),
                         en.toLocaleTimeString(Qt.locale(), Locale.ShortFormat));
        return i18nc("time range, from start to end", "%1 – %2",
                     st.toLocaleString(Qt.locale(), Locale.ShortFormat),
                     en.toLocaleString(Qt.locale(), Locale.ShortFormat));
    }
    // What the details sheet calls an event's kind; "" for a plain event.
    function _kindLabel(kind, meetingName) {
        switch (kind) {
        case "meeting": return meetingName !== "" ? i18n("Meeting on %1", meetingName) : i18n("Meeting");
        case "birthday": return i18n("Birthday");
        case "anniversary": return i18n("Anniversary");
        case "holiday": return i18n("Holiday");
        case "task": return i18n("Task");
        case "journal": return i18n("Journal entry");
        }
        return "";
    }
    function _helperErrorLabel(code) {
        switch (code) {
        case "python": return i18n("Details need Python 3, which isn't installed.");
        case "unsupported-backend": return i18n("Details need Akonadi's SQLite database, and yours uses another one.");
        case "no-database": return i18n("Akonadi's database wasn't found.");
        }
        return i18n("Couldn't read the calendar database.");
    }
    function _statusMark(status) {
        switch (status) {
        case "ACCEPTED": return "✓";
        case "DECLINED": return "✕";
        case "TENTATIVE": return "?";
        }
        return "–";
    }
    function _doRebuildEventsModel() {
        eventsModel.clear();

        var now = root.today;
        var todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate());

        // End of current week (exclusive): the first day of next week
        // Sun-first: week ends Saturday (day 6), so next week starts Sunday
        // Mon-first: week ends Sunday (day 0), so next week starts Monday
        var weekEndDay = todayStart.getDay(); // 0=Sun..6=Sat
        var daysUntilNextWeek;
        if (firstDow === 1) {
            // Mon-first: last day = Sun (0), next week starts Mon
            daysUntilNextWeek = weekEndDay === 0 ? 1 : (8 - weekEndDay);
        } else {
            // Sun-first: last day = Sat (6), next week starts Sun
            daysUntilNextWeek = weekEndDay === 0 ? 7 : (7 - weekEndDay);
        }
        var weekEnd = new Date(todayStart.getTime() + daysUntilNextWeek * 86400000);

        // The list's end. "This week" stops at the week's end; "2 weeks" at 14
        // days. Upcoming (past this week) never goes beyond this month, so the
        // month caps the other two; only the rest of this week may run into
        // the next month (late in the month, the week can).
        var monthEnd = new Date(todayStart.getFullYear(), todayStart.getMonth() + 1, 1);
        var rangeEnd = eventRange === 0 ? weekEnd
            : eventRange === 1 ? new Date(todayStart.getTime() + 14 * 86400000)
            : monthEnd;
        var lookaheadEnd = new Date(Math.max(weekEnd.getTime(), Math.min(rangeEnd.getTime(), monthEnd.getTime())));

        var todayEvents = [];
        var weekEvents = [];
        var upcomingEvents = [];
        var seen = {};

        for (var d = new Date(todayStart); d < lookaheadEnd; d = new Date(d.getTime() + 86400000)) {
            var dm = _daysModelForDate(d);
            if (!dm) continue;
            var rawEvents = dm.eventsForDate(d);
            if (!rawEvents || rawEvents.length === 0) continue;

            // QVariantList → JS array so we can sort
            var events = [];
            for (var ei = 0; ei < rawEvents.length; ei++) events.push(rawEvents[ei]);

            events.sort(function(a, b) {
                if (a.isAllDay && !b.isAllDay) return -1;
                if (!a.isAllDay && b.isAllDay) return 1;
                return a.startDateTime.getTime() - b.startDateTime.getTime();
            });

            for (var i = 0; i < events.length; i++) {
                var ev = events[i];
                // Deduplicate multi-day events
                var key = ev.title + "|" + ev.startDateTime.getTime();
                if (seen[key]) continue;
                seen[key] = true;

                var det = _matchDetails(ev);
                // The link may be a field of its own (Google's Meet link), not in the text.
                var meeting = EventInfo.findMeeting((det ? det.meetingUrl + "\n" + det.location + "\n" : "") + ev.description);
                if (!meeting && det && det.meetingUrl !== "")
                    meeting = { id: "link", name: "", url: det.meetingUrl };
                var entry = {
                    isHeader: false,
                    title: ev.title,
                    pillColor: _pillColorFor(ev),
                    isAllDay: ev.isAllDay,
                    timeLabel: "",
                    timeSuffix: "",
                    endLabel: "",
                    endSuffix: "",
                    dateLabel: ev.startDateTime.toLocaleDateString(Qt.locale(), Locale.LongFormat),
                    whenLabel: _whenLabel(ev),
                    description: ev.description || "",
                    kind: EventInfo.kind({ title: ev.title, description: ev.description, eventType: ev.eventType, meeting: meeting }),
                    meetingName: meeting ? meeting.name : "",
                    meetingUrl: meeting ? meeting.url : "",
                    detailsJson: det ? JSON.stringify({ location: det.location, organizer: det.organizer,
                                                        attendees: det.attendees, account: det.account,
                                                        calendar: det.calendar }) : ""
                };

                var dTime = d.getTime();
                var todayTime = todayStart.getTime();

                if (dTime === todayTime) {
                    if (ev.isAllDay) {
                        entry.timeLabel = i18n("All day");
                    } else {
                        var st = _clock(ev.startDateTime);
                        entry.timeLabel = st.time;
                        entry.timeSuffix = st.suffix;
                        // The end under the start, when the event has one.
                        if (ev.endDateTime && ev.endDateTime.getTime() > ev.startDateTime.getTime()) {
                            var en = _clock(ev.endDateTime);
                            entry.endLabel = en.time;
                            entry.endSuffix = en.suffix;
                        }
                    }
                    todayEvents.push(entry);
                } else if (d < weekEnd) {
                    entry.timeLabel = _formatWeekDate(d);
                    weekEvents.push(entry);
                } else {
                    entry.timeLabel = _formatUpcomingDate(d);
                    upcomingEvents.push(entry);
                }
            }
        }

        if (todayEvents.length > 0) {
            eventsModel.append({ isHeader: true, title: i18n("Events today"), pillColor: "", timeLabel: "", timeSuffix: "", endLabel: "", endSuffix: "", dateLabel: "", whenLabel: "", description: "", kind: "", meetingName: "", meetingUrl: "", detailsJson: "", isAllDay: false });
            for (var ti = 0; ti < todayEvents.length; ti++) eventsModel.append(todayEvents[ti]);
        }
        if (weekEvents.length > 0) {
            eventsModel.append({ isHeader: true, title: i18n("This week"), pillColor: "", timeLabel: "", timeSuffix: "", endLabel: "", endSuffix: "", dateLabel: "", whenLabel: "", description: "", kind: "", meetingName: "", meetingUrl: "", detailsJson: "", isAllDay: false });
            for (var wi = 0; wi < weekEvents.length; wi++) eventsModel.append(weekEvents[wi]);
        }
        if (upcomingEvents.length > 0) {
            eventsModel.append({ isHeader: true, title: i18n("Upcoming"), pillColor: "", timeLabel: "", timeSuffix: "", endLabel: "", endSuffix: "", dateLabel: "", whenLabel: "", description: "", kind: "", meetingName: "", meetingUrl: "", detailsJson: "", isAllDay: false });
            for (var ui = 0; ui < upcomingEvents.length; ui++) eventsModel.append(upcomingEvents[ui]);
        }

    }

    fullRepresentation: Item {
        id: full
        Layout.preferredWidth:  full.width  > 0 ? full.width  : 300
        Layout.preferredHeight: full.height > 0 ? full.height : 300
        Layout.minimumWidth: 160
        Layout.minimumHeight: 160

        readonly property bool isWide: full.width >= full.height * 2

        // The event whose details are open (a copy of its model row), or null.
        property var detail: null
        function showEvent(i) {
            if (i < 0 || i >= eventsModel.count) return;
            var e = eventsModel.get(i);
            var more = e.detailsJson !== "" ? JSON.parse(e.detailsJson)
                : { location: "", organizer: null, attendees: [], account: "", calendar: "" };
            full.detail = { title: e.title, pill: e.pillColor, date: e.dateLabel,
                            when: e.whenLabel, description: e.description,
                            kindLabel: root._kindLabel(e.kind, e.meetingName),
                            meetingName: e.meetingName, meetingUrl: e.meetingUrl,
                            location: more.location, organizer: more.organizer,
                            attendees: more.attendees, account: more.account,
                            calendar: more.calendar };
        }
        onIsWideChanged: detail = null

        // Type scale: everything grows with the widget.
        // Grid, dialogs and tooltips.
        readonly property real labelSize: Math.max(10, Math.round(full.height * 0.062))
        // Event card text.
        readonly property real eventSize: Math.max(10, Math.round(full.height * 0.055))
        // Section headers sit a touch above the card text.
        readonly property real eventHeaderSize: Math.round(full.eventSize * 1.12)

        readonly property real wideGap: Math.round(full.height * 0.04)

        // Type scales: the grid's, and the event list's.
        MacOSType { id: gridType;  family: sfRegular.name; base: full.labelSize }
        MacOSType { id: eventType; family: sfRegular.name; base: full.eventSize }

        StyleFade { styleColors: colors; duration: plasmoid.configuration.styleFadeMs }

        LiquidGlass {
            id: glass
            anchors.fill: parent
            radius: plasmoid.configuration.cornerRadius
            roundness: plasmoid.configuration.roundnessX10 / 10
            refractThickness: plasmoid.configuration.refractThickness
            refractIOR: plasmoid.configuration.refractIORx100 / 100
            refractScale: plasmoid.configuration.refractScale
            tint: colors.glassTint
            tintAlpha: plasmoid.configuration.tintAlphaPct / 100
            chromaStrength: plasmoid.configuration.chromaStrengthPct / 100
            specStrength: plasmoid.configuration.specStrengthPct / 100
            rimDepth: plasmoid.configuration.rimDepthPct / 100
            vibrancy: plasmoid.configuration.vibrancyPct / 100
            blurRadius: plasmoid.configuration.blurRadiusPx
            blurAlgorithm: plasmoid.configuration.blurAlgorithm
            realtimeRefraction: plasmoid.configuration.realtimeRefraction
            highlightStyle: plasmoid.configuration.highlightStyle
            highlightWidth: plasmoid.configuration.highlightWidthPct / 100
            fallbackOpacity: colors.glassFallbackOpacity
            solidMode: colors.isSolid
            solidColor: colors.solidBackground
            solidColorBottom: colors.solidBackgroundBottom
        }

        // Everything below is content: it dims while a window has focus (DimLayer).
        DimLayer {
            styleColors: colors
            // ── Left panel: Events (wide mode only) ───────────────────────────
            Item {
                id: leftPanel
                visible: full.isWide
                anchors {
                    top: parent.top
                    left: parent.left
                    bottom: parent.bottom
                    right: rightPanel.left
                    rightMargin: full.wideGap
                }

                readonly property real _cardSize: full.eventSize
                readonly property real _margin: Math.round(full.height * 0.09)
                readonly property real _cardSpacing: Math.round(full.height * 0.025)

                // Empty state
                Text {
                    anchors.centerIn: parent
                    visible: eventsModel.count === 0
                    text: i18n("No upcoming events")
                    color: colors.foreground
                    font: eventType.section
                    opacity: eventType.quaternary
                    horizontalAlignment: Text.AlignHCenter
                }

                // Section headers + event cards
                ListView {
                    id: eventsList
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        bottom: parent.bottom
                        topMargin: leftPanel._margin
                        leftMargin: leftPanel._margin
                        rightMargin: leftPanel._margin
                        bottomMargin: leftPanel._margin
                    }
                    visible: eventsModel.count > 0 && opacity > 0
                    opacity: full.detail ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    model: eventsModel
                    spacing: leftPanel._cardSpacing
                    clip: true
                    interactive: contentHeight > height

                    delegate: Item {
                        width: eventsList.width
                        height: loader.height

                        Loader {
                            id: loader
                            width: parent.width
                            sourceComponent: model.isHeader ? sectionHeaderComponent : eventCardComponent
                            onLoaded: {
                                if (model.isHeader) {
                                    item.headerTitle = model.title;
                                    item.isFirstHeader = (index === 0);
                                } else {
                                    item.cardTitle = model.title;
                                    item.cardTime = model.timeLabel;
                                    item.cardTimeSuffix = model.timeSuffix;
                                    item.cardEnd = model.endLabel;
                                    item.cardIndex = index;
                                    item.cardEndSuffix = model.endSuffix;
                                    item.cardPill = model.pillColor;
                                }
                            }
                        }
                    }
                }

                Component {
                    id: sectionHeaderComponent
                    Text {
                        property string headerTitle: ""
                        property bool isFirstHeader: false

                        text: headerTitle
                        color: colors.foreground
                        font: eventType.section
                        opacity: eventType.tertiary
                        topPadding: isFirstHeader ? 0 : leftPanel._cardSpacing
                        height: Math.round(font.pixelSize * 1.4) + topPadding
                    }
                }

                Component {
                    id: eventCardComponent
                    EventCard {
                        property string cardTitle: ""
                        property string cardTime: ""
                        property string cardTimeSuffix: ""
                        property string cardEnd: ""
                        property string cardEndSuffix: ""
                        property string cardPill: ""
                        property int cardIndex: -1

                        hoverActive: colors.showMotion
                        width: parent ? parent.width : 0
                        title: cardTitle
                        timeLabel: cardTime
                        timeSuffix: cardTimeSuffix
                        endLabel: cardEnd
                        endSuffix: cardEndSuffix
                        pillColor: cardPill
                        titleFont: eventType.label
                        timeFont: eventType.body
                        tintOpacity: colors.eventCardTintOpacity
                        tintHoverOpacity: colors.eventCardHoverOpacity
                        tintPressOpacity: colors.eventCardPressOpacity
                        onClicked: full.showEvent(cardIndex)
                    }
                }

                // ── Details of the tapped event: replaces the list; a tap anywhere closes it ──
                Item {
                    id: detailSheet
                    anchors.fill: parent
                    opacity: full.detail ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

                    TapHandler { onTapped: full.detail = null }

                    // Kept after the sheet closes, so the text doesn't go blank mid-fade.
                    property var _d: ({ title: "", pill: "", date: "", when: "", description: "",
                                        kindLabel: "", meetingName: "", meetingUrl: "", location: "",
                                        organizer: null, attendees: [], account: "", calendar: "" })
                    Connections {
                        target: full
                        function onDetailChanged() { if (full.detail) detailSheet._d = full.detail }
                    }
                    // Where the event is from: the calendar, and the account when there is one.
                    readonly property string _source: {
                        var c = _d.calendar, a = _d.account;
                        if (c !== "" && a !== "" && c !== a) return i18nc("calendar name and account", "%1 · %2", c, a);
                        return c !== "" ? c : a;
                    }
                    readonly property int _shown: Math.min(_d.attendees.length, 8)

                    Rectangle {
                        id: sheetPill
                        x: leftPanel._margin
                        y: leftPanel._margin + Math.round(eventType.base * 0.15)
                        width: 3
                        height: sheetTitle.height - Math.round(eventType.base * 0.3)
                        radius: 1.5
                        color: detailSheet._d.pill
                    }

                    Text {
                        id: sheetTitle
                        anchors.left: sheetPill.right
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: leftPanel._margin
                        y: leftPanel._margin
                        text: detailSheet._d.title
                        color: detailSheet._d.pill
                        font: eventType.title
                        wrapMode: Text.WordWrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                    }

                    // Everything under the title scrolls together.
                    Flickable {
                        anchors.left: sheetTitle.left
                        anchors.right: sheetTitle.right
                        anchors.top: sheetTitle.bottom
                        anchors.topMargin: leftPanel._cardSpacing
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: leftPanel._margin
                        clip: true
                        contentWidth: width
                        contentHeight: sheetBody.implicitHeight
                        interactive: contentHeight > height
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: sheetBody
                            width: parent.width
                            spacing: Math.round(eventType.base * 0.25)

                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: detailSheet._d.kindLabel
                                color: detailSheet._d.pill
                                opacity: eventType.emphasis
                                font: eventType.caption
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                width: parent.width
                                text: detailSheet._d.date
                                color: colors.foreground
                                opacity: eventType.emphasis
                                font: eventType.label
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                width: parent.width
                                text: detailSheet._d.when
                                color: colors.foreground
                                opacity: eventType.secondary
                                font: eventType.body
                                wrapMode: Text.WordWrap
                            }

                            // Join: the meeting's own link, as a card-style button.
                            Item {
                                visible: detailSheet._d.meetingUrl !== ""
                                width: parent.width
                                height: visible ? Math.round(eventType.base * 2.6) + leftPanel._cardSpacing : 0

                                Rectangle {
                                    id: joinButton
                                    y: leftPanel._cardSpacing
                                    width: Math.min(parent.width, joinText.implicitWidth + Math.round(eventType.base * 2))
                                    height: Math.round(eventType.base * 2.6)
                                    radius: Math.round(height * 0.3)
                                    color: detailSheet._d.pill
                                    opacity: joinArea.pressed ? colors.eventCardPressOpacity
                                           : joinArea.containsMouse ? colors.eventCardHoverOpacity
                                           : colors.eventCardTintOpacity
                                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                                }
                                Text {
                                    id: joinText
                                    anchors.centerIn: joinButton
                                    text: detailSheet._d.meetingName !== ""
                                        ? i18n("Join %1", detailSheet._d.meetingName) : i18n("Join meeting")
                                    color: detailSheet._d.pill
                                    font: eventType.label
                                    elide: Text.ElideRight
                                    width: Math.min(implicitWidth, joinButton.width - Math.round(eventType.base))
                                }
                                MouseArea {
                                    id: joinArea
                                    anchors.fill: joinButton
                                    hoverEnabled: colors.showMotion
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Qt.openUrlExternally(detailSheet._d.meetingUrl)
                                }
                            }

                            Text {
                                width: parent.width
                                visible: detailSheet._d.location !== ""
                                text: detailSheet._d.location
                                color: colors.foreground
                                opacity: eventType.secondary
                                font: eventType.body
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                width: parent.width
                                visible: text !== ""
                                text: detailSheet._source
                                color: colors.foreground
                                opacity: eventType.tertiary
                                font: eventType.caption
                                wrapMode: Text.WordWrap
                            }
                            Text {
                                width: parent.width
                                visible: root.useHelper && root.helperError !== ""
                                text: root._helperErrorLabel(root.helperError)
                                color: colors.foreground
                                opacity: eventType.tertiary
                                font: eventType.caption
                                wrapMode: Text.WordWrap
                            }

                            // Participants: the organizer, then each attendee with their answer.
                            Text {
                                width: parent.width
                                topPadding: leftPanel._cardSpacing
                                visible: detailSheet._d.attendees.length > 0
                                text: i18np("%1 participant", "%1 participants", detailSheet._d.attendees.length)
                                color: colors.foreground
                                opacity: eventType.emphasis
                                font: eventType.label
                            }
                            Text {
                                width: parent.width
                                visible: detailSheet._d.organizer !== null && detailSheet._d.attendees.length > 0
                                text: detailSheet._d.organizer
                                    ? i18n("Organized by %1", detailSheet._d.organizer.name || detailSheet._d.organizer.email) : ""
                                color: colors.foreground
                                opacity: eventType.tertiary
                                font: eventType.caption
                                elide: Text.ElideRight
                            }
                            Repeater {
                                model: detailSheet._shown
                                Text {
                                    required property int index
                                    readonly property var a: detailSheet._d.attendees[index]
                                    width: sheetBody.width
                                    text: a ? root._statusMark(a.status) + "  "
                                              + (a.me ? i18nc("a participant's name, and that it is you", "%1 (you)", a.name || a.email)
                                                      : (a.name || a.email)) : ""
                                    color: colors.foreground
                                    opacity: a && a.status === "DECLINED" ? eventType.quaternary : eventType.secondary
                                    font: eventType.body
                                    elide: Text.ElideRight
                                }
                            }
                            Text {
                                width: parent.width
                                visible: detailSheet._d.attendees.length > detailSheet._shown
                                text: i18np("and %1 more", "and %1 more", detailSheet._d.attendees.length - detailSheet._shown)
                                color: colors.foreground
                                opacity: eventType.tertiary
                                font: eventType.caption
                            }

                            Text {
                                id: sheetDescription
                                width: parent.width
                                topPadding: leftPanel._cardSpacing
                                visible: detailSheet._d.description !== ""
                                // The text is escaped; only http(s) addresses become links.
                                text: EventInfo.linkify(detailSheet._d.description)
                                textFormat: Text.RichText
                                linkColor: detailSheet._d.pill
                                onLinkActivated: link => Qt.openUrlExternally(link)
                                color: colors.foreground
                                opacity: eventType.tertiary
                                font: eventType.body
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }

            // ── Right panel: Calendar grid ────────────────────────────────────
            Item {
                id: rightPanel
                width: full.isWide ? full.height : full.width
                anchors {
                    top: parent.top
                    right: parent.right
                    bottom: parent.bottom
                }
            }

            ColumnLayout {
                id: calColumn
                parent: rightPanel
                anchors.fill: parent

                // The month name, the weekday letters and the date rows (4 to 6, as
                // the month needs) are one group. The rows are all the same
                // distance apart (rowGap), and the same border (border) is left
                // around the group on the left, right and bottom. The top gets a
                // little more, as the month name sits up in the rounded corner.
                // Gaps are measured to the figures, not to their text boxes:
                //   height = (weeks + 2) * figure + (weeks + 1) * rowGap
                //            + topBorder + border
                //   width  = 6 * colPitch + dateInk + 2 * border
                // The digits are 0.76 em tall (measured on the bundled font).
                readonly property real _figure: full.labelSize * 0.76
                readonly property real _borderPerGap: 1.3     // border = 1.3 * rowGap
                readonly property real _topExtra: 1.12        // top border = 1.12 * border
                // Week rows, eased so changing month doesn't jump.
                property real _weeks: root.weekRows
                Behavior on _weeks { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                readonly property real _rowGap: (parent.height - (_weeks + 2) * _figure)
                    / (_weeks + 1 + _borderPerGap * (1 + _topExtra))
                readonly property real _rowPitch: _figure + _rowGap
                readonly property real _border: _rowGap * _borderPerGap
                readonly property real _colPitch: (parent.width - 2 * _border - numMetrics.tightBoundingRect.width) / 6
                // A row's cell has half a row gap above and below its figure.
                anchors.leftMargin: _border - (_colPitch - numMetrics.tightBoundingRect.width) / 2
                anchors.rightMargin: anchors.leftMargin
                anchors.topMargin: _border * _topExtra - _rowGap / 2
                anchors.bottomMargin: _border - _rowGap / 2

                // A two-digit date's ink (not its advance, which has side space
                // around it), which sets where the left and right border falls.
                TextMetrics {
                    id: numMetrics
                    font: gridType.body
                    text: "20"
                }

                spacing: 0

                // --- Month header ---
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: calColumn._rowPitch

                    TextMetrics {
                        id: sMetrics
                        font: gridType.body
                        text: root.weekdayShort[0]
                    }

                    Text {
                        x: parent.width / 7 / 2 - sMetrics.width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.monthNames[root.viewMonth].toUpperCase()
                        color: colors.todayAccent
                        font: gridType.overline
                    }
                }

                // --- Weekday header (S M T W T F S) ---
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: calColumn._rowPitch

                    Row {
                        anchors.fill: parent
                        Repeater {
                            model: 7
                            delegate: Item {
                                width: parent.width / 7
                                height: parent.height
                                Text {
                                    anchors.centerIn: parent
                                    text: root.weekdayShort[index]
                                    color: colors.foreground
                                    opacity: root.isWeekendCol(index) ? gridType.quaternary : gridType.secondary
                                    font: gridType.body
                                }
                            }
                        }
                    }
                }

                // --- Day grid: 6 rows × 7 columns ---
                Item {
                    id: gridWrap
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    readonly property real cellW: width / 7
                    readonly property real cellH: height / calColumn._weeks
                    readonly property real badgeDiameter: Math.min(cellW, cellH) * 1.02

                    Grid {
                        id: dayGrid
                        anchors.fill: parent
                        rows: 6
                        columns: 7

                        Repeater {
                            model: 42
                            delegate: Item {
                                width: gridWrap.cellW
                                height: gridWrap.cellH

                                readonly property int day: root.monthDays[index] || 0
                                readonly property bool empty: day === 0
                                readonly property bool isCurrent: !empty && day === root.today.getDate() && root.viewMonth === root.today.getMonth() && root.viewYear === root.today.getFullYear()
                                readonly property bool isWeekend: root.isWeekendCol(index % 7)

                                Text {
                                    anchors.centerIn: parent
                                    visible: !empty && !isCurrent
                                    text: day
                                    color: colors.foreground
                                    opacity: isWeekend ? gridType.quaternary : 1.0
                                    font: gridType.body
                                }

                                TodayBadge {
                                    anchors.centerIn: parent
                                    width: parent.width + gridWrap.badgeDiameter * 0.30
                                    height: parent.height + gridWrap.badgeDiameter * 0.30
                                    visible: isCurrent
                                    contentRect: Qt.rect((width - parent.width) / 2, (height - parent.height) / 2, parent.width, parent.height)
                                    dayNumber: day
                                    diameter: gridWrap.badgeDiameter
                                    circleXOffset: full.labelSize * 0.04
                                    circleYOffset: -full.labelSize * 0.05
                                    fontPixelSize: full.labelSize
                                    fontFamily: sfRegular.name
                                    badgeColor: colors.todayAccent
                                    textColor: "#ffffff"
                                    punchOutText: colors.punchOutText
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
