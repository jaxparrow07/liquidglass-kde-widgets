import QtQuick

// What an event sits on, in a list and on the timeline: a wash of its colour,
// the bar on its left, stripes if the invitation isn't answered yet, and the
// hover and click.
Rectangle {
    id: surface

    property var face
    property var event
    property real washOpacity: face.styleColors.eventRowOpacity
    readonly property color ink: face.styleColors.eventInk(event.color)
    // Where text starts.
    readonly property real textX: 8.5 * face.u

    readonly property real _u: face.u
    readonly property color _wash: face.styleColors.eventWash(event.color)
    // Hovering adds the same step to a row and to a block.
    readonly property real _hover: mouse.containsMouse
        ? face.styleColors.eventRowHoverOpacity - face.styleColors.eventRowOpacity : 0
    property real _alpha: washOpacity + _hover
    Behavior on _alpha { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    signal clicked()
    onClicked: face.openEvents([event])

    property real corner: 4
    radius: Math.min(corner * _u, height / 2)
    // The event goes on past this edge, which is square then. Through Bindings:
    // the corners' own radii are new in Qt 6.7, and older only warns.
    property bool cutTop: false
    property bool cutBottom: false
    component Square: Binding { value: 0; restoreMode: Binding.RestoreBinding }
    Square { target: surface; property: "topLeftRadius"; when: surface.cutTop }
    Square { target: surface; property: "topRightRadius"; when: surface.cutTop }
    Square { target: surface; property: "bottomLeftRadius"; when: surface.cutBottom }
    Square { target: surface; property: "bottomRightRadius"; when: surface.cutBottom }
    color: Qt.rgba(_wash.r, _wash.g, _wash.b, _alpha)

    Loader {
        anchors.fill: parent
        active: surface.event.tentative === true
        sourceComponent: Canvas {
            // Drawn once, and again only for a new size or colour.
            property color ink: surface.ink
            property real alpha: surface.face.styleColors.eventStripeOpacity
            property real corner: surface.radius
            onInkChanged: requestPaint()
            onAlphaChanged: requestPaint()
            onCornerChanged: requestPaint()
            onPaint: {
                const c = getContext("2d")
                c.reset()
                c.beginPath()
                c.roundedRect(0, 0, width, height, corner, corner)
                c.clip()
                c.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, alpha)
                const step = 7 * surface._u
                c.lineWidth = step * 0.35
                c.beginPath()
                for (let x = -height; x < width + step; x += step) {
                    c.moveTo(x, height + 1)
                    c.lineTo(x + height + 1, 0)
                }
                c.stroke()
            }
        }
    }

    Rectangle {
        x: surface.face.px(3 * surface._u)
        y: surface.face.px(3 * surface._u)
        width: surface.face.px(2.5 * surface._u)
        height: parent.height - 2 * y
        radius: surface.cutTop || surface.cutBottom ? 0 : width / 2
        color: surface.ink
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: surface.face.styleColors.showMotion
        cursorShape: Qt.PointingHandCursor
        onClicked: surface.clicked()
    }
}
