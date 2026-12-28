import QtQuick

// Type tokens for widget text, the counterpart of MacOSColors.
//
// A widget makes one instance per text size it has, and uses a role instead of
// writing family, size and weight by hand:
//
//     MacOSType { id: type; family: sfRegular.name; base: full.labelSize }
//     Text { font: type.title }
//     Text { font: type.body; opacity: type.tertiary }
//
// The scale is the calendar's and weather's. The hierarchy is made of weight
// and opacity, with only the hero (a temperature) and the title (a city) bigger
// than the body, so a widget gets it right by picking the role, not by tuning
// numbers. Sizes are multiples of `base`, which stays the widget's own (usually
// a fraction of its height), so text still scales with resizing.
//
// The weights need SF Pro Display Regular, Medium and Bold loaded in the widget
// (1-common/fonts/); Qt picks the face from the family and the weight. The
// soft roles need SF Pro Soft (`ios_default_sbold_soft.otf`) as well.
QtObject {
    id: type

    // Family name of the loaded SF Pro Display.
    property string family: ""
    // Family name of the loaded SF Pro Soft (1-common/fonts/ios_default_sbold_soft.otf),
    // for the roles with rounded corners (not round ends): the date's day number.
    property string softFamily: ""
    // Body text size in px: every role is a multiple of it.
    property real base: 12
    // The small square layout: a larger hero and title, for a widget that has
    // less room to set them apart with.
    property bool compact: false

    // Weights, for components that take a weight and a size separately.
    readonly property int regular: Font.Normal
    readonly property int medium: Font.Medium
    readonly property int bold: Font.Bold

    // Text opacity. Hierarchy is weight plus these, on the same foreground.
    readonly property real emphasis: 0.85
    readonly property real secondary: 0.70
    readonly property real tertiary: 0.55
    readonly property real quaternary: 0.45

    function _font(scale, weight, tracking) {
        return Qt.font({
            family: type.family,
            pixelSize: Math.round(type.base * scale),
            weight: weight,
            letterSpacing: tracking || 0
        })
    }

    // The one big figure: a temperature.
    readonly property font hero: _font(compact ? 4.0 : 3.1, regular)
    // The widget's name for itself: a city.
    readonly property font title: _font(compact ? 1.44 : 1.25, medium)
    // A heading over a line of detail: "Precipitation", "Wind".
    readonly property font headline: _font(1.15, medium)
    // A list's section header, a little above the cards under it.
    readonly property font section: _font(1.12, regular, 0.5)
    // A line of small tracked text over a grid: the calendar's month name.
    readonly property font overline: _font(1.0, regular, 1)
    // A small figure that carries weight: the day's high and low. Medium, a
    // little above the Regular text around it (Bold was too heavy).
    readonly property font stat: _font(1.1, medium)

    // Running text: dates, forecast, event titles.
    readonly property font body: _font(1.0, regular)
    // The same size with a little weight: the forecast's day names, and the
    // weather's condition and high / low.
    readonly property font label: _font(1.0, medium)
    // The same size, emphasised: the track title over lyrics, an empty-state note.
    readonly property font strong: _font(1.0, bold)
    // Secondary detail beside body text: an event's time.
    readonly property font caption: _font(0.9, regular)
    // Marks beside a figure: the arrows by high and low.
    readonly property font micro: _font(0.8, regular)

    // The date widget's weekday and month: a Semibold, between `label` and
    // `strong`. SF Pro Display has no such file, so it is drawn from the
    // variable SF Pro (sf_pro_clock.ttf, set as `family`), whose axes can't go
    // through Qt.font: bind `dateHeaderAxes` to the Text's `font.variableAxes`.
    readonly property font dateHeader: _font(1.0, Font.DemiBold)
    readonly property var dateHeaderAxes: ({ "wght": 600, "wdth": 100 })
    // The day number of the date widget, in SF Pro Soft (a semibold whose
    // terminals are rounded rectangles; the file is Regular, so no weight is
    // asked for or Qt would fake a bold): its digits are 0.454 of the tile tall
    // (the font's are 0.70 em), and pulled together a little, as in Apple's widget.
    readonly property font dayNumber: Qt.font({
        family: type.softFamily,
        pixelSize: Math.round(type.base * 3.75),
        weight: Font.Normal,
        letterSpacing: -type.base * 0.11
    })

    // The event widgets (Events, Up Next), whose `base` is 10 pt of Apple's 164 pt
    // small tile. `trak: 0` turns off SF Pro Display's own tracking table, which
    // spreads text this small far too wide; the tracking here is fitted to
    // Apple's widgets instead, so it also scales. Needs Qt 6.6; older only sets it looser.
    function _eventFont(scale, weight, tracking) {
        return Qt.font({
            family: type.family,
            pixelSize: Math.max(1, Math.round(type.base * scale)),
            weight: weight,
            letterSpacing: type.base * (tracking || 0),
            features: { "trak": 0 }
        })
    }
    readonly property font eventTitle: _eventFont(1.0, bold, 0.053)
    readonly property font eventTime: _eventFont(1.0, medium, 0.03)
    // "3 more events".
    readonly property font eventMore: _eventFont(1.0, medium, 0.06)
    // A day over its events ("TOMORROW", "SUNDAY, 13 DEC") and the timeline's
    // hours. From the variable SF Pro: bind `eventDayAxes` as for `dateHeader`.
    readonly property font eventDay: _eventFont(1.0, Font.DemiBold, 0.037)
    readonly property var eventDayAxes: ({ "wght": 690, "wdth": 100 })
    // The big day number over today's events.
    readonly property font eventDate: _eventFont(3.4, regular)

    // Now-playing: a track title above its artist.
    readonly property font mediaTitle: _font(1.37, bold)
    readonly property font mediaArtist: _font(1.0, medium)
}
