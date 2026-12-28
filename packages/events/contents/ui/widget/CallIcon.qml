import QtQuick
import QtQuick.Shapes

// The outline of a video camera, for an event with a video call: a rounded
// body and its lens. 9.5 x 6.5 pt, on Apple's scale `u`.
Shape {
    id: icon

    property real u: 1
    property color color: "white"

    width: 9.5 * u
    height: 6.5 * u
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        scale: Qt.size(icon.u, icon.u)
        strokeColor: icon.color
        strokeWidth: 0.65 * icon.u
        fillColor: "transparent"
        joinStyle: ShapePath.RoundJoin
        capStyle: ShapePath.RoundCap
        PathSvg {
            path: "M1.6 0.3 H5.6 A1.3 1.3 0 0 1 6.9 1.6 V4.9 A1.3 1.3 0 0 1 5.6 6.2 H1.6"
                + " A1.3 1.3 0 0 1 0.3 4.9 V1.6 A1.3 1.3 0 0 1 1.6 0.3 Z"
                + " M6.9 2.7 L9.2 1 V5.5 L6.9 3.8"
        }
    }
}
