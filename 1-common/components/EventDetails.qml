import QtQuick
import "eventInfo.js" as EventInfo

// The details of one event: title, kind, date and time, a Join button for a video
// call and, with the Akonadi helper on, location, calendar and participants, then
// the description. It takes the place of the widget's content: the widget fades
// that out while `open` is true. A tap anywhere closes it.
//
//     EventDetails { id: sheet; anchors.fill: parent; styleColors: colors; ... }
//     sheet.showEvent(event)      // an EventSource event
Item {
    id: sheet

    property QtObject styleColors
    property real margin: 18
    // Between the groups of lines.
    property real spacing: 6
    // Body text size, which the paddings follow.
    property real base: 10
    property font titleFont
    property font labelFont
    property font bodyFont
    property font captionFont
    // Follow styleColors.eventInk (monochrome in glass) instead of the calendar's
    // own colour in every style.
    property bool useInk: false
    // Why the details helper didn't work ("" when it did, or is off).
    property string helperError: ""

    property bool open: false
    function showEvent(ev) {
        const more = ev.details || {};
        _d = {
            title: ev.title, color: ev.color,
            date: ev.start.toLocaleDateString(Qt.locale(), Locale.LongFormat),
            when: _whenLabel(ev), description: ev.description || "",
            kindLabel: _kindLabel(ev.kind, ev.meetingName || ""),
            meetingName: ev.meetingName || "", meetingUrl: ev.meetingUrl || "",
            location: more.location || "", organizer: more.organizer || null,
            attendees: more.attendees || [], account: more.account || "", calendar: more.calendar || ""
        };
        body.contentY = 0;
        open = true;
    }
    function close() { open = false }

    // Kept after the sheet closes, so the text doesn't go blank mid-fade.
    property var _d: ({ title: "", color: "#000000", date: "", when: "", description: "",
                        kindLabel: "", meetingName: "", meetingUrl: "", location: "",
                        organizer: null, attendees: [], account: "", calendar: "" })
    readonly property color ink: useInk ? styleColors.eventInk(_d.color) : _d.color
    // Where the event is from: the calendar, and the account when there is one.
    readonly property string _source: {
        const c = _d.calendar, a = _d.account;
        if (c !== "" && a !== "" && c !== a) return i18nc("calendar name and account", "%1 · %2", c, a);
        return c !== "" ? c : a;
    }
    readonly property int _shown: Math.min(_d.attendees.length, 8)

    opacity: open ? 1 : 0
    visible: opacity > 0
    enabled: open
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

    TapHandler { onTapped: sheet.close() }

    // For its opacities.
    MacOSType { id: type }

    // The "when" line: "All day", "4:30 PM – 4:45 PM", or both
    // ends with their dates when the event runs past midnight.
    function _whenLabel(ev) {
        // `timed`: it fills the day it was opened from, but has a start and end of its own.
        if (ev.allDay && ev.timed !== true) return i18n("All day");
        var st = ev.start, en = ev.end;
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
    // An event's kind; "" for a plain event.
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

    Rectangle {
        id: sheetPill
        x: sheet.margin
        y: sheet.margin + Math.round(sheet.base * 0.15)
        width: 3
        height: sheetTitle.height - Math.round(sheet.base * 0.3)
        radius: 1.5
        color: sheet.ink
    }

    Text {
        id: sheetTitle
        anchors.left: sheetPill.right
        anchors.leftMargin: 8
        anchors.right: parent.right
        anchors.rightMargin: sheet.margin
        y: sheet.margin
        text: sheet._d.title
        color: sheet.ink
        font: sheet.titleFont
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        elide: Text.ElideRight
    }

    // Everything under the title scrolls together.
    Flickable {
        id: body
        anchors.left: sheetTitle.left
        anchors.right: sheetTitle.right
        anchors.top: sheetTitle.bottom
        anchors.topMargin: sheet.spacing
        anchors.bottom: parent.bottom
        anchors.bottomMargin: sheet.margin
        clip: true
        contentWidth: width
        contentHeight: sheetBody.implicitHeight
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: sheetBody
            width: parent.width
            spacing: Math.round(sheet.base * 0.25)

            Text {
                width: parent.width
                visible: text !== ""
                text: sheet._d.kindLabel
                color: sheet.ink
                opacity: type.emphasis
                font: sheet.captionFont
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                text: sheet._d.date
                color: sheet.styleColors.foreground
                opacity: type.emphasis
                font: sheet.labelFont
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                text: sheet._d.when
                color: sheet.styleColors.foreground
                opacity: type.secondary
                font: sheet.bodyFont
                wrapMode: Text.WordWrap
            }

            // Join: the meeting's own link, as a card-style button.
            Item {
                visible: sheet._d.meetingUrl !== ""
                width: parent.width
                height: visible ? Math.round(sheet.base * 2.6) + sheet.spacing : 0

                Rectangle {
                    id: joinButton
                    y: sheet.spacing
                    width: Math.min(parent.width, joinText.implicitWidth + Math.round(sheet.base * 2))
                    height: Math.round(sheet.base * 2.6)
                    radius: Math.round(height * 0.3)
                    color: sheet.ink
                    opacity: joinArea.pressed ? sheet.styleColors.eventCardPressOpacity
                           : joinArea.containsMouse ? sheet.styleColors.eventCardHoverOpacity
                           : sheet.styleColors.eventCardTintOpacity
                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                }
                Text {
                    id: joinText
                    anchors.centerIn: joinButton
                    text: sheet._d.meetingName !== ""
                        ? i18n("Join %1", sheet._d.meetingName) : i18n("Join meeting")
                    color: sheet.ink
                    font: sheet.labelFont
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, joinButton.width - Math.round(sheet.base))
                }
                MouseArea {
                    id: joinArea
                    anchors.fill: joinButton
                    hoverEnabled: sheet.styleColors.showMotion
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally(sheet._d.meetingUrl)
                }
            }

            Text {
                width: parent.width
                visible: sheet._d.location !== ""
                text: sheet._d.location
                color: sheet.styleColors.foreground
                opacity: type.secondary
                font: sheet.bodyFont
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                visible: text !== ""
                text: sheet._source
                color: sheet.styleColors.foreground
                opacity: type.tertiary
                font: sheet.captionFont
                wrapMode: Text.WordWrap
            }
            Text {
                width: parent.width
                visible: sheet.helperError !== ""
                text: sheet._helperErrorLabel(sheet.helperError)
                color: sheet.styleColors.foreground
                opacity: type.tertiary
                font: sheet.captionFont
                wrapMode: Text.WordWrap
            }

            // Participants: the organizer, then each attendee with their answer.
            Text {
                width: parent.width
                topPadding: sheet.spacing
                visible: sheet._d.attendees.length > 0
                text: i18np("%1 participant", "%1 participants", sheet._d.attendees.length)
                color: sheet.styleColors.foreground
                opacity: type.emphasis
                font: sheet.labelFont
            }
            Text {
                width: parent.width
                visible: sheet._d.organizer !== null && sheet._d.attendees.length > 0
                text: sheet._d.organizer
                    ? i18n("Organized by %1", sheet._d.organizer.name || sheet._d.organizer.email) : ""
                color: sheet.styleColors.foreground
                opacity: type.tertiary
                font: sheet.captionFont
                elide: Text.ElideRight
            }
            Repeater {
                model: sheet._shown
                Text {
                    required property int index
                    readonly property var a: sheet._d.attendees[index]
                    width: sheetBody.width
                    text: a ? sheet._statusMark(a.status) + "  "
                              + (a.me ? i18nc("a participant's name, and that it is you", "%1 (you)", a.name || a.email)
                                      : (a.name || a.email)) : ""
                    color: sheet.styleColors.foreground
                    opacity: a && a.status === "DECLINED" ? type.quaternary : type.secondary
                    font: sheet.bodyFont
                    elide: Text.ElideRight
                }
            }
            Text {
                width: parent.width
                visible: sheet._d.attendees.length > sheet._shown
                text: i18np("and %1 more", "and %1 more", sheet._d.attendees.length - sheet._shown)
                color: sheet.styleColors.foreground
                opacity: type.tertiary
                font: sheet.captionFont
            }

            Text {
                id: sheetDescription
                width: parent.width
                topPadding: sheet.spacing
                visible: sheet._d.description !== ""
                // The text is escaped; only http(s) addresses become links.
                text: EventInfo.linkify(sheet._d.description, Qt.rgba(sheet.ink.r, sheet.ink.g, sheet.ink.b, 1).toString())
                textFormat: Text.RichText
                onLinkActivated: link => Qt.openUrlExternally(link)
                color: sheet.styleColors.foreground
                opacity: type.tertiary
                font: sheet.bodyFont
                wrapMode: Text.Wrap
            }
        }
    }
}
