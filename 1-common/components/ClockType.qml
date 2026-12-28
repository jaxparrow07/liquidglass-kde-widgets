import QtQuick

// Type tokens for the clocks, the counterpart of MacOSType for faces whose
// text is sized from the face, not from a body size.
//
// Dial clocks (analog and city, SF Pro Rounded Medium): sizes are fractions of
// the face radius, or of a grid cell's face for the city names under it.
//
//     ClockType { id: type; family: sfProRounded.name; radius: face.r }
//     Text { font: type.numeral }
//
// Digital clocks (SF Pro Clock, a variable font): Qt.font can't carry the
// weight and width axes, so these are the numbers to hand to
// `font.variableAxes` (through a Binding, so Qt < 6.7 only warns) and to size
// the text from. They were fitted to screenshots of Apple's widgets.
QtObject {
    id: type

    property string family: ""
    // Dial face radius in px.
    property real radius: 50
    // A grid cell's face size in px, for the city names under it.
    property real cell: 0

    readonly property int weight: Font.Medium

    function _font(px, min) {
        return Qt.font({
            family: type.family,
            pixelSize: Math.max(min, Math.round(px)),
            weight: type.weight
        })
    }

    // The hour numerals.
    readonly property font numeral: _font(radius * 0.17, 8)
    // The larger numerals of the three-numeral dials.
    readonly property font numeralLarge: _font(radius * 0.238, 10)
    // City code and hour offset inside the dial.
    readonly property font annotation: _font(radius * 0.16, 8)
    // A city's code, or its name under the face in the wide grid.
    readonly property font cityName: _font(cell * 0.13, 8)
    // The day word and offset under the name.
    readonly property font cityDetail: _font(cell * 0.13 * 0.9, 8)

    // Digital clocks. Time: digits 0.434 of the smaller side tall.
    readonly property real timeWeight: 520
    readonly property real timeWidth: 45
    readonly property real timeHeight: 0.434
    // City code and offset over and under the time: cap height 0.064 of the side.
    readonly property real annotationWeight: 510
    readonly property real annotationWidth: 100
    readonly property real annotationCap: 0.064
}
