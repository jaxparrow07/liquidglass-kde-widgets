.pragma library

// Where the 60 ticks go around a widget's edge, laid out like Apple's clock
// widgets (measured on screenshots of them):
//   * each tick points at the centre, at its true clock angle;
//   * all share one thickness and sit in a band of constant width that runs
//     parallel to the edges. A slanted tick is therefore a little longer than
//     one at the middle of a side (1/cos of its slant: 1.24x at most next to a
//     corner), which is what makes them all look the same size.
// Don't widen the band at the corners or push corner ticks outward: that is
// what made corner ticks look bigger than the rest.
//
// Used by TickRing.qml (the digital clocks) and HourDial.qml (the analog
// clocks with edge ticks). Clock convention: 0° = 12 o'clock, clockwise.

// The band's centre line is a rounded rect `inset` px inside the widget.
// Apple's corner on it is tight (5% of the side). It only opens up for very
// round widgets, so ticks stay on the glass: the widget's corner is turned
// into the circle that cuts equally deep along the diagonal, then shrunk by
// 1.5 insets, which leaves ordinary corners on Apple's 5%.
function bandCorner(minSide, cornerRadius, roundness, inset, hw, hh) {
    const r = Math.min(cornerRadius, minSide / 2)
    const n = Math.max(2, roundness)
    const circleR = r * (1 - Math.pow(0.5, 1 / n)) / (1 - Math.SQRT1_2)
    return Math.min(hw, hh, Math.max(0.05 * minSide, circleR - 1.5 * inset))
}

// Where the ray from the centre along (dx, dy) crosses a rounded rect with
// half-extents (hw, hh) and corner radius r: the distance t, and the cosine
// of the angle between the ray and the outline's normal there.
function rayHit(dx, dy, hw, hh, r) {
    const ax = Math.abs(dx), ay = Math.abs(dy)
    const tx = ax > 1e-9 ? hw / ax : Infinity
    const ty = ay > 1e-9 ? hh / ay : Infinity
    let t = Math.min(tx, ty)
    let cos = tx < ty ? ax : ay
    // Corner circle centre, in the positive quadrant.
    const cx = hw - r, cy = hh - r
    if (r > 0 && t * ax > cx && t * ay > cy) {
        const along = ax * cx + ay * cy
        t = along + Math.sqrt(Math.max(0, along * along - (cx * cx + cy * cy - r * r)))
        cos = (ax * (t * ax - cx) + ay * (t * ay - cy)) / r
    }
    return { t: t, cos: cos }
}

// The 60 ticks of a width x height widget. `inset` (edge to the middle of the
// band), `length` (a tick at the middle of a side, round caps included) and
// `lineWidth` are in px. Returns, per tick, its direction (dx, dy), its outer
// and inner end points, and t (centre to the middle of the band).
function layout(width, height, inset, length, lineWidth, cornerRadius, roundness) {
    const minSide = Math.min(width, height)
    const cx = width / 2, cy = height / 2
    const hw = Math.max(1, cx - inset)
    const hh = Math.max(1, cy - inset)
    const corner = bandCorner(minSide, cornerRadius, roundness, inset, hw, hh)
    const ticks = new Array(60)
    for (let i = 0; i < 60; i++) {
        const rad = i * 6 * Math.PI / 180
        const dx = Math.sin(rad), dy = -Math.cos(rad)
        const hit = rayHit(dx, dy, hw, hh, corner)
        // Capped at 45° of slant, for widgets stretched far from square.
        const visible = length / Math.max(Math.SQRT1_2, hit.cos)
        // The round caps add one line width to what gets stroked.
        const half = Math.max(0.05, (visible - lineWidth) / 2)
        ticks[i] = {
            dx: dx, dy: dy, t: hit.t,
            outer: { x: cx + (hit.t + half) * dx, y: cy + (hit.t + half) * dy },
            inner: { x: cx + (hit.t - half) * dx, y: cy + (hit.t - half) * dy }
        }
    }
    return ticks
}
