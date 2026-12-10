import QtQuick

Item {
    id: hf

    property var slots: []
    property string iconSet: "default"
    property color textColor: "#ffffff"
    property color secondaryTextColor: "#ffffff"
    property real secondaryOpacity: 0.65
    property string fontFamily: ""
    property real baseFontSize: 12
    property real horizontalPadding: 0
    // 0 = from the row's height (the panel's look); else this many px.
    property real iconPx: 0
    // 0 = from the row's height; else this many px between time, icon and temperature.
    property real gapPx: 0

    readonly property real _fontSize: baseFontSize * 1.0
    readonly property real _innerWidth: Math.max(0, hf.width - hf.horizontalPadding * 2)

    // The columns are evenly spaced (centre to centre) and the first and last
    // sit on the left and right margins, so they line up with the other
    // elements. The edge columns' own widths decide where their centres go.
    property real _firstW: 0
    property real _lastW: 0
    readonly property real _pitch: hf.slots.length > 1
        ? (hf._innerWidth - hf._firstW / 2 - hf._lastW / 2) / (hf.slots.length - 1)
        : 0
    function _reportEdges() {
        const n = hf.slots.length
        const a = rep.itemAt(0)
        const b = rep.itemAt(n - 1)
        hf._firstW = a ? a.width : 0
        hf._lastW = b ? b.width : 0
    }
    onSlotsChanged: Qt.callLater(hf._reportEdges)

    Repeater {
        id: rep
        model: hf.slots.length

        Column {
            readonly property int _count: Math.max(1, hf.slots.length)
            readonly property var slot: index < hf.slots.length ? hf.slots[index] : null

            x: _count === 1
                ? (hf.width - width) / 2
                : hf.horizontalPadding + hf._firstW / 2 + hf._pitch * index - width / 2
            onWidthChanged: Qt.callLater(hf._reportEdges)
            Component.onCompleted: Qt.callLater(hf._reportEdges)
            y: (hf.height - height) / 2
            spacing: hf.gapPx > 0 ? hf.gapPx : Math.round(hf.height * 0.04)

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: slot ? slot.displayTime : "--"
                color: hf.secondaryTextColor
                opacity: hf.secondaryOpacity
                font.family: hf.fontFamily
                font.pixelSize: hf._fontSize
                font.weight: Font.Regular
            }

            WeatherIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                iconName: slot ? slot.iconName : "sunny"
                iconSet: hf.iconSet
                iconSize: hf.iconPx > 0 ? hf.iconPx : Math.round(hf.height * 0.36)
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: {
                    if (!slot) return "--"
                    if (slot.isSunEvent) return slot.sunEventType
                    return slot.temp + "°"
                }
                color: hf.textColor
                opacity: slot && slot.isSunEvent ? hf.secondaryOpacity : 1.0
                font.family: hf.fontFamily
                font.pixelSize: hf._fontSize
                font.weight: Font.Regular
            }
        }
    }
}
