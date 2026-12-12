import QtQuick
import "../components"

// The face of the date widget: the weekday and month over the day number,
// laid out on the largest square that fits, as in Apple's small Calendar
// widget. Sizes come from `type` (MacOSType, base = a fraction of the square);
// positions are fractions of the square, measured from a screenshot of
// Apple's widget so the baselines match.
Item {
    id: face

    // Already localised strings ("Fri", "Dec", "11").
    property string weekday: ""
    property string month: ""
    property string day: ""

    property MacOSType typeScale
    // The weekday is the accent (red, or white on dark glass).
    property color weekdayColor: "white"
    property color textColor: "white"
    property real monthOpacity: 0.55
    property real dayOpacity: 0.85

    readonly property real side: Math.min(width, height)

    // A weekday or month label: the `dateHeader` role, with the variable
    // font's axes. They can't go through `font:`, and a Binding on
    // `font.variableAxes` would replace a `font:` binding, so the role is taken
    // apart. The Binding is also what lets Qt older than 6.7 (no variable
    // axes) only warn, and keep the DemiBold the role asks for.
    component HeaderText: Text {
        id: label
        font.family: face.typeScale.dateHeader.family
        font.pixelSize: face.typeScale.dateHeader.pixelSize
        font.weight: face.typeScale.dateHeader.weight
        font.letterSpacing: face.typeScale.dateHeader.letterSpacing
        Binding { target: label; property: "font.variableAxes"; value: face.typeScale.dateHeaderAxes }
    }

    // Baselines, as fractions of the square's height.
    readonly property real headerBaseline: 0.293
    readonly property real dayBaseline: 0.841

    Item {
        id: square
        width: face.side
        height: face.side
        anchors.centerIn: parent

        Row {
            id: header
            anchors.horizontalCenter: parent.horizontalCenter
            y: face.headerBaseline * square.height - weekdayText.baselineOffset
            spacing: Math.round(face.typeScale.base * 0.22)

            HeaderText {
                id: weekdayText
                text: face.weekday
                color: face.weekdayColor
            }
            HeaderText {
                text: face.month
                color: face.textColor
                opacity: face.monthOpacity
            }
        }

        Text {
            id: dayText
            anchors.horizontalCenter: parent.horizontalCenter
            // Qt tracks after the last digit too, which moves the ink right of
            // centre by half of it.
            anchors.horizontalCenterOffset: font.letterSpacing / 2
            y: face.dayBaseline * square.height - baselineOffset
            text: face.day
            font: face.typeScale.dayNumber
            color: face.textColor
            opacity: face.dayOpacity
        }
    }
}
