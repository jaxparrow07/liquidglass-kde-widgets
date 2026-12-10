import QtQuick
import "../components/perimeterTicks.js" as PerimeterTicks

// 60 static ticks around the edge. The 12 hour positions (every 5th tick) are
// brighter, thicker and longer: their inner tips land on a circle of radius
// hourCircleRadiusFrac x (min-side / 2), pulled back 10% toward the edge.
//
// Where the ticks go is shared with the digital clocks' TickRing.qml (see
// components/perimeterTicks.js): radial ticks of one thickness in a band of
// constant width along the edges, so corner ticks are no bigger than the rest.
Item {
    id: root

    // Fractions of the widget's smaller side.
    // Widget edge to the outer end of a tick at the middle of a side.
    property real outerInset: 0.05
    // Length of a minor tick at the middle of a side, round caps included.
    property real tickLength: 0.026
    property real tickThickness: 0.0106
    // Hour ticks are ~32% thicker than the minor ticks.
    property real hourThicknessScale: 1.3225

    // The glass's corner, so the band can follow a very round widget.
    property real cornerRadius: 100
    property real roundness: 5.5

    property real baseOpacity: 0.18
    property real hourOpacity: 0.225
    property color tickColor: "#ffffff"

    // Inner tips of the 12 hour ticks land on a circle of this radius
    // (as a fraction of min-side / 2).
    property real hourCircleRadiusFrac: 0.699

    readonly property real _minSide: Math.min(width, height)
    readonly property real _lineWidth: Math.max(1.5, tickThickness * _minSide)
    readonly property real _hourLineWidth: _lineWidth * hourThicknessScale

    property var _ticksOuter: []
    property var _ticksInner: []  // minor ticks
    property var _hourInner: []   // hour ticks (circle-based inner endpoints)

    function _rebuild() {
        const ticks = PerimeterTicks.layout(width, height,
                                            (outerInset + tickLength / 2) * _minSide,
                                            tickLength * _minSide, _lineWidth,
                                            cornerRadius, roundness);
        const cx = width / 2, cy = height / 2;
        const circleR = hourCircleRadiusFrac * _minSide / 2;
        _ticksOuter = ticks.map(t => t.outer);
        _ticksInner = ticks.map(t => t.inner);
        // Hour ticks share the minor ticks' outer end and reach in to the
        // circle, then come back 10% of their length.
        _hourInner = ticks.map(t => {
            const x = cx + t.dx * circleR, y = cy + t.dy * circleR;
            return { x: x + (t.outer.x - x) * 0.10, y: y + (t.outer.y - y) * 0.10 };
        });
        canvas.requestPaint();
    }

    onWidthChanged:                _rebuild()
    onHeightChanged:               _rebuild()
    onOuterInsetChanged:           _rebuild()
    onTickLengthChanged:           _rebuild()
    onTickThicknessChanged:        _rebuild()
    onCornerRadiusChanged:         _rebuild()
    onRoundnessChanged:            _rebuild()
    onHourCircleRadiusFracChanged: _rebuild()
    Component.onCompleted:         _rebuild()

    onBaseOpacityChanged:         canvas.requestPaint()
    onHourOpacityChanged:         canvas.requestPaint()
    onHourThicknessScaleChanged:  canvas.requestPaint()
    onTickColorChanged:           canvas.requestPaint()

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

            ctx.lineCap = "round";
            ctx.lineJoin = "round";
            ctx.strokeStyle = Qt.rgba(root.tickColor.r, root.tickColor.g, root.tickColor.b, 1);

            for (let i = 0; i < 60; i++) {
                const isHour = (i % 5 === 0);
                ctx.globalAlpha = isHour ? root.hourOpacity : root.baseOpacity;
                ctx.lineWidth = isHour ? root._hourLineWidth : root._lineWidth;

                const o  = root._ticksOuter[i];
                const ii = isHour ? root._hourInner[i] : root._ticksInner[i];

                ctx.beginPath();
                ctx.moveTo(ii.x, ii.y);
                ctx.lineTo(o.x, o.y);
                ctx.stroke();
            }
            ctx.globalAlpha = 1;
        }
    }
}
