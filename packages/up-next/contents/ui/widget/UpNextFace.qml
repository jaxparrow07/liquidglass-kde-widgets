import QtQuick
import QtQuick.Window
import "../components"
import "../components/eventFormat.js" as EventFormat

// The face of the Up Next widget. Picks one of three layouts from its size:
//
//   small     today's date and its next events (1x1)
//   wide      the same, and the days after it in a second column (2x1)
//   timeline  today and tomorrow hour by hour (2x2; taller, more hours: 2x4)
//
// It is handed to every part as `face`, which reads the data, colours, type and
// scale from here. All measures are Apple's points (a small tile is 164 pt, a
// large one 344) times `u`, taken from screenshots of its widget.
Item {
    id: root

    // An EventSource: days, upcoming, now, ready.
    property var source
    property QtObject styleColors
    // SF Pro Display, and the variable SF Pro for day names and hours.
    property string family
    property string headerFamily

    // Opens the details of an event; of several, a list of them to pick from first.
    function openEvents(events) {
        if (events.length > 1) { picker.show(events); return }
        picker.close()
        details.showEvent(events[0])
    }

    readonly property string layout: width >= height * 1.6 ? "wide"
        : Math.min(width, height) < 260 ? "small" : "timeline"

    // Size of one of Apple's points. The wide layout stops growing where the
    // small one does, and shows more events instead.
    readonly property real u: Math.max(0.1, layout === "timeline" ? Math.min(width, height) / 344
        : layout === "wide" ? Math.min(height / 164, 1.6) : Math.min(width, height) / 164)
    // On a whole device pixel, so lines and small bars stay sharp.
    readonly property real _dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    function px(v) { return Math.round(v * _dpr) / _dpr }

    readonly property var locale: Qt.locale()
    readonly property bool h24: EventFormat.uses24h(locale)
    readonly property real suffixPx: type.eventTime.pixelSize * 0.8

    readonly property var days: source && source.days ? source.days : []
    readonly property var upcoming: source && source.upcoming ? source.upcoming : []
    readonly property date now: source ? source.now : new Date()
    // Only changes with the hour: what the timeline's layout depends on.
    readonly property int nowHour: now.getHours()
    readonly property bool ready: source ? source.ready === true : false

    // Today's events that aren't over.
    readonly property var today: upcoming.length > 0 && upcoming[0].offset === 0 ? upcoming[0].events : []
    readonly property var laterDays: upcoming.filter(d => d.offset > 0)

    function dayTitle(day) {
        return (day.offset === 1 ? i18n("Tomorrow") : locale.toString(day.date, "dddd, d MMM"))
            .toLocaleUpperCase(locale.name.replace("_", "-"))
    }

    readonly property MacOSType type: MacOSType { family: root.family; base: 10 * root.u }
    readonly property MacOSType headerType: MacOSType { family: root.headerFamily; base: 10 * root.u }

    // The details' title and small print.
    MacOSType { id: titleType; family: root.family; base: 12.5 * root.u }
    MacOSType { id: captionType; family: root.family; base: 9 * root.u }

    Loader {
        anchors.fill: parent
        opacity: details.open || picker.open ? 0 : 1
        visible: opacity > 0
        enabled: !details.open && !picker.open
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        sourceComponent: root.layout === "wide" ? wideView : root.layout === "small" ? smallView : timelineView
    }
    Component { id: smallView; SmallView { face: root } }
    Component { id: wideView; WideView { face: root } }
    Component { id: timelineView; TimelineView { face: root } }

    readonly property alias details: details
    EventPicker {
        id: picker
        anchors.fill: parent
        face: root
    }
    EventDetails {
        id: details
        anchors.fill: parent
        styleColors: root.styleColors
        useInk: true
        margin: 18 * root.u
        spacing: 6 * root.u
        base: root.type.base
        titleFont: titleType.eventTitle
        labelFont: root.type.eventTitle
        bodyFont: root.type.eventTime
        captionFont: captionType.eventTime
        helperError: root.source && root.source.helperError ? root.source.helperError : ""
    }
}
