import QtQuick

Item {
    id: marquee

    property string text: ""
    // From the widget's MacOSType (mediaTitle, mediaArtist, strong).
    property font textFont
    property color textColor: "#ffffff"
    property real textOpacity: 1.0
    property int scrollSpeed: 45
    property int initialPause: 5000
    property int endPause: 3000
    property int maxLoops: 2
    property bool scrollEnabled: true
    // False while a window has focus (MacOSColors.showMotion): a long title
    // shows elided instead of scrolling.
    property bool motion: true
    property int horizontalAlignment: Text.AlignLeft

    clip: true

    readonly property bool effectivelyVisible: {
        var item = marquee
        while (item) {
            if (!item.visible || item.opacity <= 0) return false
            item = item.parent
        }
        return true
    }

    Text {
        id: label
        text: marquee.text
        textFormat: Text.PlainText
        font: marquee.textFont
        color: marquee.textColor
        opacity: marquee.textOpacity
        elide: needsScrolling ? Text.ElideNone : Text.ElideRight
        width: needsScrolling ? implicitWidth : parent.width
        // Alignment only applies when the text fits; while scrolling, x is animated.
        horizontalAlignment: needsScrolling ? Text.AlignLeft : marquee.horizontalAlignment

        property bool needsScrolling: marquee.scrollEnabled && marquee.motion && implicitWidth > marquee.width

        x: 0

        SequentialAnimation on x {
            id: scrollAnim
            running: marquee.effectivelyVisible && label.needsScrolling
            loops: marquee.maxLoops
            onRunningChanged: if (!running) label.x = 0

            PauseAnimation { duration: marquee.initialPause }

            NumberAnimation {
                from: 0
                to: -(label.implicitWidth - marquee.width)
                duration: label.needsScrolling
                    ? (label.implicitWidth - marquee.width) * marquee.scrollSpeed
                    : 0
                easing.type: Easing.Linear
            }

            PauseAnimation { duration: marquee.endPause }

            NumberAnimation {
                from: -(label.implicitWidth - marquee.width)
                to: 0
                duration: label.needsScrolling
                    ? (label.implicitWidth - marquee.width) * marquee.scrollSpeed
                    : 0
                easing.type: Easing.Linear
            }

            PauseAnimation { duration: marquee.endPause }
        }

        Connections {
            target: marquee
            function onTextChanged() {
                scrollAnim.stop()
                label.x = 0
                if (label.needsScrolling) scrollAnim.restart()
            }
            function onVisibleChanged() {
                scrollAnim.stop()
                label.x = 0
                if (marquee.effectivelyVisible && label.needsScrolling) scrollAnim.restart()
            }
            function onEffectivelyVisibleChanged() {
                scrollAnim.stop()
                label.x = 0
                if (marquee.effectivelyVisible && label.needsScrolling) scrollAnim.restart()
            }
            function onWidthChanged() {
                scrollAnim.stop()
                label.x = 0
                if (label.needsScrolling) scrollAnim.restart()
            }
        }
    }
}
