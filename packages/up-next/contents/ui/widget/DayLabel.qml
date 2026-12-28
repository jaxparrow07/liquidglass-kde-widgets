import QtQuick

// A day's name: the `eventDay` role, from the variable SF Pro. Its axes can't go
// through `font:`, and a Binding on `font.variableAxes` would replace a `font:`
// binding, so the role is taken apart (as in the date widget's DateFace). Placed
// by its baseline.
Text {
    id: label

    property var face
    property real baseY: 0

    y: face.px(baseY) - baselineOffset
    color: face.styleColors.foreground
    opacity: face.type.tertiary
    elide: Text.ElideRight
    textFormat: Text.PlainText

    // The variable file only has ASCII. A name with anything else ("SÁBADO",
    // "ПЯТНИЦА") is drawn whole in SF Pro Display, not patched up letter by letter.
    font.family: /^[\x20-\x7e]*$/.test(text) ? face.headerType.eventDay.family : face.type.family
    font.pixelSize: face.headerType.eventDay.pixelSize
    font.weight: face.headerType.eventDay.weight
    font.letterSpacing: face.headerType.eventDay.letterSpacing
    font.features: face.headerType.eventDay.features
    Binding { target: label; property: "font.variableAxes"; value: label.face.headerType.eventDayAxes }
}
