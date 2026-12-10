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
// (1-common/fonts/); Qt picks the face from the family and the weight.
QtObject {
    id: type

    // Family name of the loaded SF Pro Display.
    property string family: ""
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
    // A small figure that carries weight: the day's high and low.
    readonly property font stat: _font(1.1, bold)

    // Running text: dates, forecast, event titles.
    readonly property font body: _font(1.0, regular)
    // The same size with a little weight: the forecast's day names.
    readonly property font label: _font(1.0, medium)
    // The same size, emphasised: condition, high / low.
    readonly property font strong: _font(1.0, bold)
    // Secondary detail beside body text: an event's time.
    readonly property font caption: _font(0.9, regular)
    // Marks beside a figure: the arrows by high and low.
    readonly property font micro: _font(0.8, regular)

    // Now-playing: a track title above its artist.
    readonly property font mediaTitle: _font(1.37, bold)
    readonly property font mediaArtist: _font(1.0, medium)
}
