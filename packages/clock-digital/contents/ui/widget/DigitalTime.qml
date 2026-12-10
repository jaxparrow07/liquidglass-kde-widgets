import QtQuick
import "../components"

// HH:MM in compressed SF Pro, laid out like Apple's Clock and World Clock
// widgets (measured on screenshots of them, in units of the digit height h):
//   * proportional digits, so a 1 sits as close to its neighbours as any
//     other digit (Apple's "21:22");
//   * the colon is two round dots 0.165 h across, centred at 24% and 76% of
//     the way down the digits, with the same 0.061 h of empty space to the
//     ink on either side, whatever the digits are;
//   * the whole time is centred on its ink.
//
// The font's metrics below are those of sf_pro_clock.ttf at the weight and
// width used (units of the em), so nothing has to be measured at runtime.
Item {
    id: root

    property int hour: 12       // 1..12, or 0..23 in 24-hour mode
    property bool use24Hour: false
    property int minute: 0      // 0..59
    // Desired font size. The rendered size shrinks to fit `availableWidth`
    // when the time is wider (12:45 against 9:03).
    property real fontPixelSize: 48
    property real availableWidth: 0     // 0 disables auto-shrink
    property real digitOpacity: 0.55
    property color textColor: "#ffffff"
    property string fontFamily: ""

    readonly property string hourText: use24Hour
        ? (hour < 10 ? "0" + hour : String(hour))
        : String(hour)
    readonly property string minuteText: minute < 10 ? "0" + minute : String(minute)

    // Weight and width, shared by the digits and the width probe.
    ClockType { id: clockType }
    readonly property real digitWeight: clockType.timeWeight
    readonly property real digitFontWidth: clockType.timeWidth

    // sf_pro_clock.ttf at that weight and width, in em: the digits' height
    // (overshoot included), how far below the top of a Text line they start,
    // and each proportional digit's empty space left and right of its ink.
    readonly property real _digitHeightEm: 0.7206
    readonly property real _digitTopEm: 0.2395
    readonly property var _lsbEm: [0.0334, 0.0268, 0.0274, 0.0303, 0.0249, 0.0363, 0.0340, 0.0208, 0.0295, 0.0249]
    readonly property var _rsbEm: [0.0333, 0.0574, 0.0257, 0.0285, 0.0228, 0.0267, 0.0294, 0.0231, 0.0292, 0.0284]

    readonly property real _gapH: 0.061
    readonly property real _dotH: 0.165
    readonly property var _dotCentresH: [0.243, 0.757]

    function _lsb(text) { return _lsbEm[Number(text.charAt(0))] || 0 }
    function _rsb(text) { return _rsbEm[Number(text.charAt(text.length - 1))] || 0 }

    // The size is worked out for the widest digits (a tabular digit's
    // advance), so it only changes when the hour gains or loses a digit
    // (9:59 -> 10:00), as in Apple's widget, never from minute to minute.
    Text {
        id: widestProbe
        visible: false
        text: "00"
        font.family: root.fontFamily
        font.pixelSize: 100
        font.features: ({ "tnum": 1 })
    }
    Binding {
        target: widestProbe
        property: "font.variableAxes"
        value: ({ "wght": root.digitWeight, "wdth": root.digitFontWidth })
    }

    readonly property real _gapEm: _gapH * _digitHeightEm
    readonly property real _dotEm: _dotH * _digitHeightEm
    readonly property real _widthEm:
        (hourText.length + 2) * widestProbe.implicitWidth / 200 + 2 * _gapEm + _dotEm
    readonly property real _naturalWidth: fontPixelSize * _widthEm
    readonly property real _scale:
        (availableWidth > 0 && _naturalWidth > availableWidth)
            ? availableWidth / _naturalWidth
            : 1
    readonly property real _px: fontPixelSize * _scale
    readonly property real _digitHeight: _px * _digitHeightEm
    readonly property real _dot: Math.max(3, _px * _dotEm)
    readonly property real _gap: _px * _gapEm

    // Positions along the line, from the hour's left edge.
    readonly property real _dotX: hourDigits.width - _px * _rsb(hourText) + _gap
    readonly property real _minuteX: _dotX + _dot + _gap - _px * _lsb(minuteText)
    // The ink's extent, for centring.
    readonly property real _inkLeft: _px * _lsb(hourText)
    readonly property real _inkRight: _minuteX + minuteDigits.width - _px * _rsb(minuteText)

    implicitWidth: _inkRight - _inkLeft
    implicitHeight: hourDigits.height
    width: implicitWidth
    height: implicitHeight

    Item {
        id: line
        x: -root._inkLeft
        width: root._inkRight
        height: hourDigits.height

        CondensedNumber {
            id: hourDigits
            text: root.hourText
            color: root.textColor
            opacity: root.digitOpacity
            fontFamily: root.fontFamily
            pixelSize: root._px
            weight: root.digitWeight
            fontWidth: root.digitFontWidth
        }

        Repeater {
            model: root._dotCentresH
            Rectangle {
                required property real modelData
                x: root._dotX
                y: root._px * root._digitTopEm + modelData * root._digitHeight - root._dot / 2
                width: root._dot
                height: root._dot
                radius: root._dot / 2
                color: root.textColor
                opacity: root.digitOpacity
                antialiasing: true
            }
        }

        CondensedNumber {
            id: minuteDigits
            x: root._minuteX
            text: root.minuteText
            color: root.textColor
            opacity: root.digitOpacity
            fontFamily: root.fontFamily
            pixelSize: root._px
            weight: root.digitWeight
            fontWidth: root.digitFontWidth
        }
    }
}
