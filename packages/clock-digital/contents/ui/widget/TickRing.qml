import QtQuick
import "../components/perimeterTicks.js" as PerimeterTicks

// The 60 second ticks around the edge, laid out like Apple's City Digital
// widget (measured on iOS screenshots of it). The geometry is shared with the
// analog clocks' HourDial.qml; see components/perimeterTicks.js.
Item {
    id: root

    // All three are fractions of the widget's smaller side.
    // Widget edge to the middle of the band.
    property real tickInset: 0.061
    // Width of the band: the length of a tick at the middle of a side,
    // rounded ends included.
    property real tickLength: 0.039
    property real tickThickness: 0.0106

    // The glass's corner, so the band can follow a very round widget.
    property real cornerRadius: 100
    property real roundness: 5.5

    property real baseOpacity: 0.18
    property color tickColor: "#ffffff"

    // Second-hand angle in degrees (0 = 12 o'clock, CW positive).
    property real secondHandAngle: 0

    // False while a window has focus: the head and its trail stop, and every
    // tick rests at the base opacity.
    property bool animated: true

    // How far the trailing fade extends behind the head.
    readonly property real trailingArc: 270.0

    readonly property real _minSide: Math.min(width, height)
    readonly property real _lineWidth: Math.max(1.5, tickThickness * _minSide)

    // Precomputed endpoint arrays: {x, y} for each of 60 ticks.
    property var _ticksOuter: []
    property var _ticksInner: []

    function _rebuild() {
        const ticks = PerimeterTicks.layout(width, height, tickInset * _minSide,
                                            tickLength * _minSide, _lineWidth,
                                            cornerRadius, roundness);
        _ticksOuter = ticks.map(t => t.outer);
        _ticksInner = ticks.map(t => t.inner);
        canvas.requestPaint();
    }

    onWidthChanged: _rebuild()
    onHeightChanged: _rebuild()
    onTickInsetChanged: _rebuild()
    onTickLengthChanged: _rebuild()
    onTickThicknessChanged: _rebuild()
    onCornerRadiusChanged: _rebuild()
    onRoundnessChanged: _rebuild()
    Component.onCompleted: _rebuild()

    onSecondHandAngleChanged: canvas.requestPaint()
    onBaseOpacityChanged: canvas.requestPaint()
    onAnimatedChanged: canvas.requestPaint()
    onTickColorChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Immediate

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            if (!root._ticksOuter || root._ticksOuter.length !== 60)
                return;
            const base = root.baseOpacity;
            // Comet trail length: 270° behind the prev tick.
            const trailDeg = 270.0;

            // Discrete-step head with sub-second crossfade. The trail
            // is anchored to the PREVIOUS tick (not the continuous
            // angle), so it doesn't out-bright the head crossfade. The
            // animation is still 60fps because `sHead` (the crossfade
            // fraction) is recomputed every paint, which happens every
            // 16ms via secondHandAngle updates.
            const pos = root.secondHandAngle / 6.0;
            const curIdx = Math.floor(pos) % 60;
            const prevIdx = (curIdx - 1 + 60) % 60;
            // Sub-second crossfade fraction for the head, eased.
            let fadeT = pos - Math.floor(pos);
            if (fadeT < 0)
                fadeT = 0;
            else if (fadeT > 1)
                fadeT = 1;
            const sHead = fadeT * fadeT * (3 - 2 * fadeT);

            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.lineWidth = root._lineWidth;
            ctx.strokeStyle = Qt.rgba(root.tickColor.r, root.tickColor.g, root.tickColor.b, 1);

            for (let i = 0; i < 60; i++) {
                let s = 0;   // base envelope above baseOpacity, in [0, 1]

                if (!root.animated) {
                    s = 0;
                } else if (i === curIdx) {
                    // New head: crossfade in from base to full bright.
                    s = sHead;
                } else {
                    // Trail anchored at the previous tick. Degrees this
                    // tick is BEHIND prevIdx along the dial (clockwise
                    // semantics: positive = older).
                    const angle = i * 6;
                    const prevAngle = prevIdx * 6;
                    const off = (prevAngle - angle + 360) % 360;
                    if (off >= 0 && off <= trailDeg) {
                        // u = 1 at prevIdx (head of trail), 0 at the
                        // far end where it has fully faded to base.
                        const u = 1 - off / trailDeg;
                        s = Math.pow(u, 0.6);
                    }
                }

                const op = base + (1 - base) * s;
                const o = root._ticksOuter[i];
                const ii = root._ticksInner[i];
                ctx.globalAlpha = op;
                ctx.beginPath();
                ctx.moveTo(ii.x, ii.y);
                ctx.lineTo(o.x, o.y);
                ctx.stroke();
            }
            ctx.globalAlpha = 1;
        }
    }
}
