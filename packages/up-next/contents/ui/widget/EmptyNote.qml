import QtQuick

// "No more events today", where the events would be.
Text {
    property var face

    wrapMode: Text.WordWrap
    maximumLineCount: 3
    elide: Text.ElideRight
    font: face.type.eventMore
    color: face.styleColors.foreground
    opacity: face.type.quaternary
}
